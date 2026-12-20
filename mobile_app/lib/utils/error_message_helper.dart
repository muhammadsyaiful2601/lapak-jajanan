import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Mengubah exception teknis menjadi pesan ramah bahasa Indonesia untuk
/// ditampilkan kepada pengguna akhir.
String friendlyErrorMessage(Object error) {
  // ---- Jaringan / koneksi ----
  if (error is SocketException ||
      error is TimeoutException) {
    return 'Tidak ada koneksi internet. Periksa Wi-Fi atau data seluler Anda, lalu coba lagi.';
  }

  // ---- Autentikasi (login / sesi) ----
  if (error is AuthException) {
    final message = error.message.toLowerCase();
    if (message.contains('invalid login') ||
        message.contains('invalid email') ||
        message.contains('wrong password') ||
        message.contains('invalid credentials')) {
      return 'Email atau kata sandi salah. Periksa kembali dan coba lagi.';
    }
    if (message.contains('email not confirmed')) {
      return 'Email belum dikonfirmasi. Silakan periksa kotak masuk email Anda.';
    }
    if (message.contains('session') ||
        message.contains('refresh token') ||
        message.contains('expired')) {
      return 'Sesi Anda telah berakhir. Silakan masuk lagi.';
    }
    if (message.contains('signup') || message.contains('register')) {
      return 'Gagal mendaftarkan akun. Silakan coba lagi.';
    }
    if (message.contains('password')) {
      return 'Kata sandi tidak valid. Silakan coba lagi.';
    }
    return 'Gagal memproses autentikasi. Silakan coba lagi.';
  }

  // ---- Database (PostgREST / Supabase) ----
  if (error is PostgrestException) {
    switch (error.code) {
      case '23503':
        return 'Data tidak dapat dihapus karena masih digunakan oleh data lain.';
      case '23505':
        return 'Data sudah ada / duplikat. Gunakan data yang berbeda.';
      default:
        return 'Gagal memproses data. Silakan coba beberapa saat lagi.';
    }
  }

  // ---- Penyimpanan file (Supabase Storage) ----
  if (error is StorageException) {
    return 'Gagal mengunggah file. Pastikan koneksi stabil dan coba lagi.';
  }

  // ---- Fallback umum ----
  return 'Terjadi kendala. Silakan coba lagi.';
}