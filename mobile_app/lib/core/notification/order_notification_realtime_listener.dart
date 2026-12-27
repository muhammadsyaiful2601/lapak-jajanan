import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/auth/auth_service.dart';
import 'package:lapak_jajanan/core/notification/notification_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Listener realtime untuk notifikasi pesanan baru.
///
/// Berlangganan pada insert tabel `orders` lewat Supabase Realtime. Saat ada
/// pesanan baru, menampilkan notifikasi Android melalui `NotificationService`
/// (saluran `orders_channel`) dengan nomor pesanan dan total singkat.
///
/// Notifikasi tidak duplikat: satu orderId hanya berbunyi/muncul sekali.
///
/// Keterbatasan penting: notifikasi lokal hanya bisa ditampilkan oleh proses
/// aplikasi yang hidup. Karena itu tidak ada notifikasi saat aplikasi benar-
/// salah ditutup (termasuk di-suspend di iOS atau di-force-stop di Android)
/// tanpa push notification (FCM/APNs) dari server. Untuk mengurangi kehilangan
/// pesanan, listener ini:
/// - melakukan catch-up: mengambil pesanan yang dibuat setelah watermark terakhir
///   dinaikkan (disimpan di SharedPreferences) dan menampilkan notifikasi untuk
///   yang belum diberitahukan saat subscribe/ulang koneksi;
/// - menyambung ulang saat aplikasi kembali ke foreground (resumed).
class OrderNotificationRealtimeListener extends ConsumerStatefulWidget {
  const OrderNotificationRealtimeListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<OrderNotificationRealtimeListener> createState() =>
      _OrderNotificationRealtimeListenerState();
}

class _OrderNotificationRealtimeListenerState
    extends ConsumerState<OrderNotificationRealtimeListener> {
  RealtimeChannel? _channel;
  StreamSubscription<AuthState>? _authSubscription;
  AppLifecycleListener? _lifecycle;
  bool _listening = false;
  SharedPreferences? _prefs;
  DateTime? _watermark;
  final Set<String> _announcedIds = <String>{};
  bool _catchUpRunning = false;

  static const String _watermarkKey = 'last_order_notification_at';
  static const int _catchUpLimit = 50;
  static const Duration _catchUpWindow = Duration(hours: 12);

  @override
  void initState() {
    super.initState();
    _authSubscription = AuthService.authChanges.listen(
      (state) => state.session == null ? _onSignedOut() : _startListening(),
      onError: (Object error, StackTrace stackTrace) {
        _reportError(error, stackTrace, 'listening to authentication changes');
      },
    );
    _lifecycle = AppLifecycleListener(onResume: _onResume);
    if (AuthService.isAuthenticated) _startListening();
  }

  void _onResume() {
    if (!AuthService.isAuthenticated) return;
    if (_channel == null) {
      unawaited(_start());
    } else {
      unawaited(_catchUp());
    }
  }

  void _startListening() {
    if (_listening) return;
    _listening = true;
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      await _subscribe();
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, 'subscribing to new orders');
    }
    await _catchUp();
  }

  Future<void> _subscribe() async {
    final client = Supabase.instance.client;
    if (client.auth.currentSession == null) return;

    final userId = client.auth.currentUser?.id ?? 'staff';
    _channel = client
        .channel(
          'order-notification-$userId-${DateTime.now().microsecondsSinceEpoch}',
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'orders',
          callback: (payload) async {
            await _announceRecord(payload.newRecord);
          },
        )
        .subscribe();
  }

  Future<void> _announceRecord(Map<String, dynamic> record) async {
    final orderId = record['id'] as String? ?? '';
    if (orderId.isEmpty) return;
    if (_announcedIds.contains(orderId)) return;

    await _ensurePrefs();

    final createdAt = _parseDate(record['created_at']);
    if (createdAt != null && createdAt.isBefore(_effectiveWatermark())) {
      return;
    }

    final ticketCode = record['ticket_code'] as String? ?? '';
    final total = (record['subtotal_amount'] as num?)?.toDouble() ?? 0;
    final locationId = record['location_id'] as String?;

    String? locationName;
    if (locationId != null && locationId.isNotEmpty) {
      try {
        final row = await Supabase.instance.client
            .from('locations')
            .select('name')
            .eq('id', locationId)
            .maybeSingle();
        if (row != null) {
          locationName = row['name'] as String?;
        }
      } catch (_) {
        // Nama lokasi bersifat opsional; lanjutkan tanpa nama lokasi.
      }
    }

    _announcedIds.add(orderId);
    await NotificationService.instance.showNewOrderNotification(
      orderId: orderId,
      ticketCode: ticketCode,
      total: total,
      locationName: locationName,
    );
    if (createdAt != null &&
        (_watermark == null || createdAt.isAfter(_watermark!))) {
      _watermark = createdAt;
      final prefs = _prefs;
      if (prefs != null) {
        await prefs.setString(
          _watermarkKey,
          createdAt.toUtc().toIso8601String(),
        );
      }
    }
  }

  Future<SharedPreferences> _ensurePrefs() async {
    final existing = _prefs;
    if (existing != null) return existing;
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;
    if (_watermark == null) {
      final raw = prefs.getString(_watermarkKey);
      _watermark = raw == null ? null : DateTime.tryParse(raw)?.toUtc();
    }
    return prefs;
  }

  DateTime _effectiveWatermark() {
    final now = DateTime.now().toUtc();
    final oldest = now.subtract(_catchUpWindow);
    final watermark = _watermark;
    if (watermark == null) return now.subtract(const Duration(minutes: 10));
    return watermark.isBefore(oldest) ? oldest : watermark;
  }

  DateTime? _parseDate(dynamic value) {
    if (value is DateTime) return value.toUtc();
    if (value is String) return DateTime.tryParse(value)?.toUtc();
    return null;
  }

  Future<void> _catchUp() async {
    if (_catchUpRunning) return;
    _catchUpRunning = true;
    try {
      await _ensurePrefs();
      final client = Supabase.instance.client;
      if (client.auth.currentSession == null) return;
      final from = _effectiveWatermark();
      final rows = await client
          .from('orders')
          .select('id,ticket_code,subtotal_amount,location_id,created_at')
          .gte('created_at', from.toIso8601String())
          .order('created_at', ascending: true)
          .limit(_catchUpLimit);
      for (final dynamic row in rows) {
        if (row is Map<String, dynamic>) {
          await _announceRecord(row);
        } else if (row is Map) {
          await _announceRecord(Map<String, dynamic>.from(row));
        }
      }
      if (rows.length < _catchUpLimit) {
        _setWatermark(DateTime.now().toUtc());
      }
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, 'catch-up notifications');
    } finally {
      _catchUpRunning = false;
    }
  }

  void _setWatermark(DateTime value) {
    _watermark = value;
    final prefs = _prefs;
    if (prefs != null) {
      unawaited(
        prefs.setString(_watermarkKey, value.toUtc().toIso8601String()),
      );
    }
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _lifecycle = null;
    unawaited(_authSubscription?.cancel());
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      unawaited(_stopListeningService(channel));
    }
    super.dispose();
  }

  void _onSignedOut() {
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      unawaited(_stopListeningService(channel));
    }
    _listening = false;
  }

  Future<void> _stopListeningService(RealtimeChannel channel) async {
    try {
      await Supabase.instance.client.removeChannel(channel);
    } catch (error, stackTrace) {
      _reportError(error, stackTrace, 'unsubscribing from new orders');
    }
  }

  void _reportError(Object error, StackTrace stackTrace, String action) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'order notification listener',
        context: ErrorDescription('while $action'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
