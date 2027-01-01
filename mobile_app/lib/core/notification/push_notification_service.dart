import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:lapak_jajanan/core/auth/auth_service.dart';
import 'package:lapak_jajanan/core/notification/notification_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Integrasi Firebase Cloud Messaging untuk notifikasi pesanan baru.
///
/// Tugas utamanya:
/// - meminta izin notifikasi (termasuk `POST_NOTIFICATIONS` Android 13+ lewat
///   `NotificationService`),
/// - mendaftarkan / memperbarui FCM token ke tabel `device_tokens` setelah login,
/// - membersihkan token saat logout atau token di-refresh,
/// - menampilkan pop-up lokal saat pesanan FCM masuk di foreground,
/// - mengarahkan pengguna ke halaman pesanan saat notifikasi diketuk.
class PushNotificationService {
  PushNotificationService._();

  static final PushNotificationService instance = PushNotificationService._();

  bool _firebaseReady = false;
  bool _attached = false;
  String? _registeredToken;
  StreamSubscription<AuthState>? _authSubscription;
  StreamSubscription<String>? _tokenRefreshSubscription;
  StreamSubscription<RemoteMessage>? _openedAppSubscription;

  /// Dipanggil dari `main()` setelah `Firebase.initializeApp()` berhasil.
  void markFirebaseReady() => _firebaseReady = true;

  bool get isSupported =>
      _firebaseReady && !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Minta izin notifikasi FCM (iOS & Android 13+).
  Future<void> requestPermission() async {
    if (!isSupported) return;
    try {
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
    } catch (error, stackTrace) {
      debugPrint('Gagal meminta izin notifikasi FCM: $error\n$stackTrace');
    }
  }

  /// Mulai mendengarkan perubahan sesi, pembaruan token, dan ketukan notifikasi.
  ///
  /// Dipanggil sekali dari `AppBootstrap` setelah `Supabase.initialize`.
  Future<void> attach() async {
    if (_attached || !AuthService.isInitialized || !isSupported) return;
    _attached = true;

    // Hapus token sebelum sesi login dihapus agar RLS masih mengizinkan DELETE.
    AuthService.onBeforeSignOut = clearToken;

    _tokenRefreshSubscription = FirebaseMessaging.instance.onTokenRefresh
        .listen(
          (token) {
            final user = AuthService.currentUser;
            if (user != null) {
              unawaited(_upsertToken(token: token, userId: user.id));
            }
          },
          onError: (Object error) {
            debugPrint('Gagal memproses pembaruan FCM token: $error');
          },
        );

    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
    _openedAppSubscription = FirebaseMessaging.onMessageOpenedApp.listen(
      _handleOpenedMessage,
    );
    try {
      final initialMessage = await FirebaseMessaging.instance
          .getInitialMessage();
      if (initialMessage != null) _handleOpenedMessage(initialMessage);
    } catch (error) {
      debugPrint('Gagal membaca pesan FCM pembuka aplikasi: $error');
    }

    _authSubscription = AuthService.authChanges.listen(
      (state) {
        final user = state.session?.user;
        if (state.session != null && user != null) {
          unawaited(_syncToken(user.id));
        } else {
          unawaited(clearToken());
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Gagal memproses auth untuk FCM: $error\n$stackTrace');
      },
    );

    final currentUser = AuthService.currentUser;
    if (currentUser != null) {
      unawaited(_syncToken(currentUser.id));
    }
  }

  /// Hentikan semua subscription (berguna untuk pengujian / hot restart).
  Future<void> dispose() async {
    if (AuthService.onBeforeSignOut == clearToken) {
      AuthService.onBeforeSignOut = null;
    }
    await _authSubscription?.cancel();
    await _tokenRefreshSubscription?.cancel();
    await _openedAppSubscription?.cancel();
    _authSubscription = null;
    _tokenRefreshSubscription = null;
    _openedAppSubscription = null;
    _attached = false;
  }

  /// Dipanggil dari `firebaseMessagingBackgroundHandler` di `main.dart`.
  Future<void> handleBackgroundMessage(RemoteMessage message) async {
    // Android/iOS otomatis menampilkan notifikasi berisi payload `notification`
    // saat aplikasi di background/terminated; tampilkan lokal hanya bila tidak ada.
    if (message.notification != null) return;
    await NotificationService.instance.initialize();
    _handleForegroundMessage(message);
  }

  /// Ambil token FCM lalu simpan ke Supabase untuk user yang baru login.
  Future<void> _syncToken(String userId) async {
    if (!isSupported) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.isEmpty) return;
      await _upsertToken(token: token, userId: userId);
    } catch (error, stackTrace) {
      debugPrint('Gagal mengambil FCM token: $error\n$stackTrace');
    }
  }

  Future<void> _upsertToken({
    required String token,
    required String userId,
  }) async {
    if (!AuthService.isInitialized || !isSupported) return;
    final platform = Platform.isAndroid ? 'android' : 'ios';
    try {
      final client = AuthService.client;
      // Bersihkan token lama milik user yang sama agar tidak menumpuk.
      await client
          .from('device_tokens')
          .delete()
          .eq('user_id', userId)
          .neq('fcm_token', token);
      await client.from('device_tokens').upsert({
        'user_id': userId,
        'fcm_token': token,
        'platform': platform,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'fcm_token');
      _registeredToken = token;
    } catch (error, stackTrace) {
      debugPrint('Gagal menyimpan FCM token ke Supabase: $error\n$stackTrace');
    }
  }

  /// Menerapkan ulang token FCM milik user aktif ke `device_tokens`.
  ///
  /// Mengembalikan `false` bila FCM tidak didukung (mis. web) atau gagal.
  Future<bool> refreshToken() async {
    final user = AuthService.currentUser;
    if (user == null || !isSupported) return false;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.isEmpty) return false;
      await _upsertToken(token: token, userId: user.id);
      return true;
    } catch (error, stackTrace) {
      debugPrint('Gagal refresh FCM token: $error\n$stackTrace');
      return false;
    }
  }

  /// Status izin notifikasi perangkat (false bila FCM tidak didukung).
  Future<bool> hasNotificationPermission() async {
    if (!isSupported) return false;
    try {
      final settings = await FirebaseMessaging.instance
          .getNotificationSettings();
      return settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
    } catch (error, stackTrace) {
      debugPrint('Gagal membaca izin notifikasi: $error\n$stackTrace');
      return false;
    }
  }

  /// Hapus token dari Supabase dan perangkat saat logout.
  Future<void> clearToken() async {
    final token = _registeredToken;
    _registeredToken = null;
    if (token == null || token.isEmpty) return;

    if (AuthService.isInitialized) {
      try {
        await AuthService.client
            .from('device_tokens')
            .delete()
            .eq('fcm_token', token);
      } catch (error) {
        debugPrint('Gagal menghapus FCM token dari Supabase: $error');
      }
    }

    if (isSupported) {
      try {
        await FirebaseMessaging.instance.deleteToken();
      } catch (error) {
        debugPrint('Gagal menghapus FCM token perangkat: $error');
      }
    }
  }

  void _handleForegroundMessage(RemoteMessage message) {
    final data = message.data;
    if (message.notification == null && data.isEmpty) return;
    NotificationService.instance.showNewOrderNotification(
      orderId: data['order_id'] ?? message.messageId ?? '',
      ticketCode: data['ticket_code'] ?? 'Pesanan Baru',
      customerName: data['customer_name'],
      total: double.tryParse(data['total_amount'] ?? '') ?? 0,
      body: message.notification?.body,
    );
  }

  void _handleOpenedMessage(RemoteMessage message) {
    NotificationService.instance.handleFcmTap(message.data);
  }
}
