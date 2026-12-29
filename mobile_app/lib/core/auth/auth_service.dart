import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Pembungkus tipis Supabase Auth untuk portal Admin & Owner.
///
/// Catatan: `appRouter` dibuat sebelum `Supabase.initialize` selesai, sehingga
/// semua getter di sini harus aman dipanggil saat client belum siap.
class AuthService {
  const AuthService._();

  static bool get isConfigured => AppConfig.isConfigured;

  /// True bila `Supabase.initialize` sudah dijalankan.
  static bool get isInitialized {
    try {
      Supabase.instance.client;
      return true;
    } catch (_) {
      return false;
    }
  }

  static SupabaseClient get client => Supabase.instance.client;

  static User? get currentUser =>
      isInitialized ? client.auth.currentUser : null;

  static String? get currentUserEmail => currentUser?.email;

  static bool get isAuthenticated =>
      isInitialized && client.auth.currentSession != null;

  static Stream<AuthState> get authChanges => isInitialized
      ? client.auth.onAuthStateChange
      : const Stream<AuthState>.empty();

  /// Dijalankan sebelum sesi logout dihapus (mis. membersihkan FCM token
  /// selagi JWT masih aktif sehingga RLS mengizinkan penghapusan).
  static Future<void> Function()? onBeforeSignOut;

  /// Masuk dengan email & kata sandi staf yang dibuat di dashboard Supabase.
  static Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    return client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  /// Kirim tautan reset kata sandi ke email staf.
  ///
  /// Tautan memakai *Site URL* yang diatur pada dashboard Supabase
  /// (Authentication → URL Configuration).
  static Future<void> resetPassword(String email) async {
    await client.auth.resetPasswordForEmail(email.trim());
  }

  static Future<void> signOut() async {
    if (isInitialized) {
      try {
        await onBeforeSignOut?.call();
      } catch (_) {
        // Kegagalan membersihkan token tidak boleh menghalangi logout.
      }
      await client.auth.signOut();
    }
  }
}

/// Notifier yang memberi tahu `GoRouter` setiap kali status login berubah.
///
/// [attach] dipanggil dari `AppBootstrap` setelah `Supabase.initialize`,
/// karena router dibuat lebih dahulu.
class AuthRefreshNotifier extends ChangeNotifier {
  StreamSubscription<AuthState>? _subscription;

  void attach() {
    if (!AuthService.isInitialized || _subscription != null) return;
    _subscription = AuthService.authChanges.listen((_) => notifyListeners());
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
