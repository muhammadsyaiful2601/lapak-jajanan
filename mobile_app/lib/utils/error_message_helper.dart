import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Mengubah exception teknis menjadi pesan ramah bahasa Indonesia untuk
/// ditampilkan kepada pengguna akhir.
String friendlyErrorMessage(Object error) {
  // ---- Jaringan / koneksi ----
  if (error is SocketException || error is TimeoutException) {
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
    if (message.contains('already registered') ||
        message.contains('already been registered')) {
      return 'Alamat email tersebut sudah digunakan akun lain.';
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
    // Log detail teknis ke debug console untuk QA.
    // ignore: avoid_print
    print(
      'PostgrestException: code=${error.code}, message=${error.message}, '
      'details=${error.details}, hint=${error.hint}',
    );

    switch (error.code) {
      case 'PGRST205':
      case '42P01':
        return 'Tabel database belum tersedia. Jalankan migrasi database lalu coba lagi.';
      case '42703':
        return 'Struktur kolom database belum sesuai. Jalankan migrasi database lalu coba lagi.';
      case '22003':
        return 'Nilai angka melebihi batas maksimum yang didukung sistem.';
      case '22001':
        return 'Teks yang dimasukkan terlalu panjang dan melebihi batas karakter.';
      case '23505':
        return 'Data yang sama sudah terdaftar di sistem.';
      case '23503':
        return 'Data terkait tidak ditemukan atau sudah dihapus.';
      case '23502':
        return 'Ada data wajib yang belum terisi.';
      case '42501':
        return 'Akses ditolak. Periksa izin akun atau kebijakan database.';
      default:
        final message = error.message.toLowerCase();
        if (message.contains('could not find the table') ||
            message.contains('does not exist') ||
            message.contains('schema cache')) {
          return 'Tabel/kolom database belum tersedia. Jalankan migrasi database lalu coba lagi.';
        }
        return 'Gagal memproses data (${error.code ?? 'tanpa kode'}). Silakan coba beberapa saat lagi.';
    }
  }

  // ---- Penyimpanan file (Supabase Storage) ----
  if (error is StorageException) {
    return 'Gagal mengunggah file. Pastikan koneksi stabil dan coba lagi.';
  }

  // ---- Fallback umum ----
  return 'Terjadi kendala. Silakan coba lagi.';
}
