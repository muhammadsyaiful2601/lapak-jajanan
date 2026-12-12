import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Konfigurasi aplikasi dari `.env` atau `--dart-define`.
///
/// Contoh:
/// ```bash
/// flutter run \
///   --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
///   --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_xxx
/// ```
class AppConfig {
  const AppConfig._();

  static const String _definedSupabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
  );
  static const String _definedPublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  /// Kompatibilitas dengan project Supabase lama yang masih memakai anon key.
  static const String _definedAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );

  static String get supabaseUrl => _definedSupabaseUrl.isNotEmpty
      ? _definedSupabaseUrl
      : _envValue('SUPABASE_URL');

  static String get supabasePublishableKey => _definedPublishableKey.isNotEmpty
      ? _definedPublishableKey
      : _envValue('SUPABASE_PUBLISHABLE_KEY');

  static String get supabaseAnonKey => _definedAnonKey.isNotEmpty
      ? _definedAnonKey
      : _envValue('SUPABASE_ANON_KEY');

  static String get apiKey => supabasePublishableKey.isNotEmpty
      ? supabasePublishableKey
      : supabaseAnonKey;

  static String _envValue(String name) {
    if (!dotenv.isInitialized) return '';
    final value = dotenv.env[name];
    if (value != null && value.isNotEmpty) return value;
    return dotenv.env['VITE_$name'] ?? '';
  }

  /// True jika URL dan key Supabase sudah tersedia.
  static bool get isConfigured =>
      supabaseUrl.startsWith('https://') && apiKey.isNotEmpty;
}
