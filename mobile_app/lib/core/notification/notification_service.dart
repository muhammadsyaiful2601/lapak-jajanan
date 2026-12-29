import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:lapak_jajanan/core/auth/auth_service.dart';
import 'package:lapak_jajanan/core/router/app_router.dart';
import 'package:lapak_jajanan/core/update/app_update_dialog.dart';
import 'package:lapak_jajanan/core/update/app_update_github_service.dart';

/// Halaman yang dibuka saat notifikasi pesanan diketuk.
///
/// Owner tetap berada di shell owner, sedangkan admin/kasir diarahkan ke
/// halaman Pesanan Pelanggan. Sebelumnya tujuan `/riwayat` tidak terdaftar
/// sehingga GoRouter menampilkan halaman "Halaman tidak ditemukan".
@visibleForTesting
String orderNotificationRoute({String? role, String? currentPath}) {
  final normalizedRole = role?.trim().toLowerCase();
  final isOwner =
      normalizedRole == 'owner' ||
      (currentPath != null && currentPath.startsWith('/owner'));
  return isOwner ? '/owner' : '/admin/orders';
}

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

  // Menyimpan payload notifikasi yang diketuk saat navigator belum siap,
  // misalnya ketika aplikasi dibuka dari kondisi terminated.
  NotificationResponse? _pendingResponse;
  String? _pendingFcmRoute;
  int _pendingAttempts = 0;

  // ID notifikasi tetap agar notifikasi update tidak duplikat.
  static const int _updateNotificationId = 1001;

  bool get isInitialized => _initialized;

  /// Inisialisasi plugin dan buat 2 channel notifikasi Android.
  Future<void> initialize() async {
    if (_initialized) return;

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const initializationSettings = InitializationSettings(
      android: androidSettings,
    );

    await _plugin.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidPlugin != null) {
      await androidPlugin.createNotificationChannel(_ordersChannel);
      await androidPlugin.createNotificationChannel(_updatesChannel);
    }

    _initialized = true;

    // Saat aplikasi dibuka dari kondisi terminated lewat notifikasi,
    // callback onDidReceiveNotificationResponse tidak selalu dipanggil.
    // Payload launch disimpan dulu dan diproses setelah router siap.
    try {
      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp ?? false) {
        _pendingResponse = launchDetails?.notificationResponse;
      }
    } catch (error) {
      debugPrint('Gagal membaca payload launch notifikasi: $error');
    }
  }

  /// Proses notifikasi yang meluncurkan aplikasi dari kondisi terminated.
  ///
  /// Dipanggil `AppBootstrap` setelah UI dan router siap. Bila navigator
  /// belum tersedia, percobaan diulang beberapa frame agar tidak membuka
  /// halaman yang salah atau kehilangan aksi notifikasi.
  Future<void> handlePendingLaunchNotification() async {
    final response = _pendingResponse;
    if (response == null && _pendingFcmRoute == null) return;

    final navigatorContext = appNavigatorKey.currentContext;
    if (navigatorContext == null || !navigatorContext.mounted) {
      if (_pendingAttempts >= 5) {
        _pendingResponse = null;
        _pendingFcmRoute = null;
        _pendingAttempts = 0;
        return;
      }
      _pendingAttempts++;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(handlePendingLaunchNotification());
      });
      return;
    }

    _pendingResponse = null;
    _pendingAttempts = 0;
    if (response != null) {
      await _handleNotificationResponse(response);
    }

    final fcmRoute = _pendingFcmRoute;
    _pendingFcmRoute = null;
    if (fcmRoute != null) _goToRoute(fcmRoute);
  }

  /// Buka halaman tujuan saat notifikasi FCM diketuk, termasuk saat aplikasi
  /// dibuka dari kondisi terminated (navigator belum siap).
  Future<void> handleFcmTap(Map<String, dynamic> data) async {
    final route = data['route'];
    final target = route is String && route.startsWith('/') ? route : null;
    if (target == null) {
      _openOrderPage();
      return;
    }
    _pendingFcmRoute = target;
    await handlePendingLaunchNotification();
  }

  void _goToRoute(String route) {
    final navigatorContext = appNavigatorKey.currentContext;
    if (navigatorContext == null || !navigatorContext.mounted) return;
    GoRouter.of(navigatorContext).go(route);
  }

  /// Minta izin notifikasi runtime (Android 13+ / API 33+).
  Future<bool> requestPermissions() async {
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidPlugin == null) return true;
    final granted = await androidPlugin.requestNotificationsPermission();
    return granted ?? true;
  }

  /// Tampilkan notifikasi pesanan baru. Hanya sekali per orderId untuk
  /// menghindari duplikasi antara Supabase Realtime dan FCM.
  Future<void> showNewOrderNotification({
    required String orderId,
    required String ticketCode,
    required double total,
    String? locationName,
    String? customerName,
    String? body,
  }) async {
    if (!_initialized) return;
    if (orderId.isEmpty || _shownOrderIds.contains(orderId)) return;
    _shownOrderIds.add(orderId);

    final totalText = total > 0 ? ' • Rp ${total.toStringAsFixed(0)}' : '';
    final customerText = customerName == null || customerName.isEmpty
        ? ''
        : ' • $customerName';
    final locationText = locationName == null || locationName.isEmpty
        ? ''
        : ' — $locationName';
    final messageBody = body != null && body.isNotEmpty
        ? body
        : 'Pesanan baru telah diterima$customerText$locationText$totalText';

    final androidDetails = AndroidNotificationDetails(
      'orders_channel',
      'Pesanan Baru',
      channelDescription: 'Notifikasi saat ada pesanan masuk dari pelanggan.',
      importance: Importance.max,
      priority: Priority.high,
      category: AndroidNotificationCategory.message,
      visibility: NotificationVisibility.public,
      playSound: true,
      enableVibration: true,
      channelShowBadge: true,
      icon: '@mipmap/ic_launcher',
    );

    final platformDetails = NotificationDetails(android: androidDetails);

    await _plugin.show(
      orderId.hashCode.abs() % 100000,
      'Pesanan Masuk: $ticketCode',
      messageBody,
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

  Future<void> _onNotificationTapped(NotificationResponse response) async {
    final navigatorContext = appNavigatorKey.currentContext;
    if (navigatorContext == null || !navigatorContext.mounted) {
      _pendingResponse = response;
      unawaited(handlePendingLaunchNotification());
      return;
    }
    await _handleNotificationResponse(response);
  }

  Future<void> _handleNotificationResponse(
    NotificationResponse response,
  ) async {
    final payload = response.payload;
    if (payload == null || payload == 'app_update') {
      await _openUpdateDialog();
    } else {
      _openOrderPage();
    }
  }

  Future<void> _openUpdateDialog() async {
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
  }

  void _openOrderPage() {
    final navigatorContext = appNavigatorKey.currentContext;
    if (navigatorContext == null || !navigatorContext.mounted) return;

    final router = GoRouter.of(navigatorContext);
    final currentPath = router.routerDelegate.currentConfiguration.uri.path;
    final roleValue = AuthService.currentUser?.appMetadata['role'];
    final target = orderNotificationRoute(
      role: roleValue is String ? roleValue : null,
      currentPath: currentPath,
    );
    router.go(target);
  }

  static final AndroidNotificationChannel _ordersChannel =
      AndroidNotificationChannel(
        'orders_channel',
        'Pesanan Baru',
        description: 'Notifikasi saat ada pesanan masuk dari pelanggan.',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        showBadge: true,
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
