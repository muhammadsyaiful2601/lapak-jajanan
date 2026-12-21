import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/auth/auth_service.dart';
import 'package:lapak_jajanan/core/notification/notification_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Listener realtime untuk notifikasi pesanan baru.
///
/// Berlangganan pada insert tabel `orders` lewat Supabase Realtime. Saat ada
/// pesanan baru, menampilkan notifikasi Android melalui `NotificationService`
/// (saluran `orders_channel`) dengan nomor pesanan dan total singkat.
///
/// Notifikasi tidak duplikat: satu orderId hanya berbunyi/muncul sekali.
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
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    _authSubscription = AuthService.authChanges.listen(
      (state) => state.session == null ? _onSignedOut() : _startListening(),
      onError: (Object error, StackTrace stackTrace) {
        _reportError(error, stackTrace, 'listening to authentication changes');
      },
    );
    if (AuthService.isAuthenticated) _startListening();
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
  }

  Future<void> _subscribe() async {
    final client = Supabase.instance.client;
    if (client.auth.currentSession == null) return;

    final userId = client.auth.currentUser?.id ?? 'staff';
    _channel = client
        .channel('order-notification-$userId-${DateTime.now().microsecondsSinceEpoch}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'orders',
          callback: (payload) async {
            await _handleNewOrder(payload);
          },
        )
        .subscribe();
  }

  Future<void> _handleNewOrder(PostgresChangePayload payload) async {
    final record = payload.newRecord;
    final orderId = record['id'] as String? ?? '';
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

    if (orderId.isNotEmpty) {
      await NotificationService.instance.showNewOrderNotification(
        orderId: orderId,
        ticketCode: ticketCode,
        total: total,
        locationName: locationName,
      );
    }
  }

  @override
  void dispose() {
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
