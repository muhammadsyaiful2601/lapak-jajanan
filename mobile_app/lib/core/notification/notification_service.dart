import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:lapak_jajanan/core/router/app_router.dart';
import 'package:lapak_jajanan/core/update/app_update_dialog.dart';
import 'package:lapak_jajanan/core/update/app_update_github_service.dart';

/// Layanan notifikasi lokal Android untuk Lapak Jajanan.
///
/// Membuat 2 saluran notifikasi:
/// 1. `orders_channel` — Importance.tinggi, prioritas tinggi, suara aktif.
///    Dipicu saat ada pesanan baru masuk dari listener Supabase Realtime.
/// 2. `updates_channel` — Importance.default. Dipicu saat pengecekan
///    pembaruan aplikasi menemukan versi lebih baru.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  final _shownOrderIds = <String>{};
  bool _initialized = false;

  // ID notifikasi tetap agar notifikasi update tidak duplikat.
  static const int _updateNotificationId = 1001;

  bool get isInitialized => _initialized;

  /// Inisialisasi plugin dan buat 2 channel notifikasi Android.
  Future<void> initialize() async {
    if (_initialized) return;

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initializationSettings = InitializationSettings(android: androidSettings);

    await _plugin.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );

    final androidPlugin =
        _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      await androidPlugin.createNotificationChannel(_ordersChannel);
      await androidPlugin.createNotificationChannel(_updatesChannel);
    }

    _initialized = true;
  }

  /// Tampilkan notifikasi pesanan baru. Hanya sekali per orderId untuk
  /// menghindari duplikasi.
  Future<void> showNewOrderNotification({
    required String orderId,
    required String ticketCode,
    required double total,
    String? locationName,
  }) async {
    if (!_initialized) return;
    if (_shownOrderIds.contains(orderId)) return;
    _shownOrderIds.add(orderId);

    final totalText = total > 0 ? ' • Rp ${total.toStringAsFixed(0)}' : '';
    final locationText = locationName == null || locationName.isEmpty
        ? ''
        : ' — $locationName';

    final androidDetails = AndroidNotificationDetails(
      'orders_channel',
      'Pesanan Baru',
      channelDescription: 'Notifikasi saat ada pesanan masuk dari pelanggan.',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      icon: '@mipmap/ic_launcher',
    );

    final platformDetails = NotificationDetails(android: androidDetails);

    await _plugin.show(
      orderId.hashCode.abs() % 100000,
      'Pesanan Masuk: $ticketCode',
      'Pesanan baru telah diterima$locationText$totalText',
      platformDetails,
      payload: orderId,
    );
  }

  /// Tampilkan notifikasi pembaruan aplikasi tersedia.
  ///
  /// Saat diklik, membuka dialog pembaruan aplikasi.
  Future<void> showUpdateAvailableNotification({
    required String versionName,
    required int versionCode,
  }) async {
    if (!_initialized) return;

    final androidDetails = AndroidNotificationDetails(
      'updates_channel',
      'Pembaruan Aplikasi',
      channelDescription: 'Notifikasi saat versi aplikasi baru tersedia.',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      playSound: false,
      enableVibration: false,
      icon: '@mipmap/ic_launcher',
    );

    final platformDetails = NotificationDetails(android: androidDetails);

    await _plugin.show(
      _updateNotificationId,
      'Pembaruan Tersedia',
      'Versi $versionName ($versionCode) sudah tersedia.',
      platformDetails,
      payload: 'app_update',
    );
  }

  Future<void> _onNotificationTapped(
    NotificationResponse response,
  ) async {
    final payload = response.payload;
    if (payload == null || payload == 'app_update') {
      // Arahkan ke dialog pembaruan aplikasi.
      final navigatorContext = appNavigatorKey.currentContext;
      if (navigatorContext == null || !navigatorContext.mounted) return;
      final service = GitHubAppUpdateService();
      try {
        final info = await service.checkForUpdate();
        if (info != null && navigatorContext.mounted) {
          await showAppUpdateDialog(navigatorContext, info);
        }
      } catch (error) {
        debugPrint('Gagal membuka dialog pembaruan: $error');
      }
    } else {
      // Notifikasi pesanan — navigasi ke halaman riwayat.
      final navigatorContext = appNavigatorKey.currentContext;
      if (navigatorContext == null || !navigatorContext.mounted) return;
      try {
        GoRouter.of(navigatorContext).go('/riwayat');
      } catch (_) {}
    }
  }

  static final AndroidNotificationChannel _ordersChannel =
      AndroidNotificationChannel(
    'orders_channel',
    'Pesanan Baru',
    description: 'Notifikasi saat ada pesanan masuk dari pelanggan.',
    importance: Importance.max,
    playSound: true,
  );

  static final AndroidNotificationChannel _updatesChannel =
      AndroidNotificationChannel(
    'updates_channel',
    'Pembaruan Aplikasi',
    description: 'Notifikasi saat versi aplikasi baru tersedia.',
    importance: Importance.defaultImportance,
    playSound: false,
  );
}
