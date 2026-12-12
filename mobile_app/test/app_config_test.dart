import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';

void main() {
  setUp(() => dotenv.clean());
  tearDown(() => dotenv.clean());

  test('memuat kredensial Supabase dari konfigurasi dotenv', () {
    dotenv.loadFromString(
      envString: '''
SUPABASE_URL=https://lapak.supabase.co
SUPABASE_PUBLISHABLE_KEY=sb_publishable_test
''',
    );

    expect(AppConfig.supabaseUrl, 'https://lapak.supabase.co');
    expect(AppConfig.apiKey, 'sb_publishable_test');
    expect(AppConfig.isConfigured, isTrue);
  });

  test('mendukung anon key lama dari konfigurasi dotenv', () {
    dotenv.loadFromString(
      envString: '''
SUPABASE_URL=https://lapak.supabase.co
SUPABASE_ANON_KEY=anon_test
''',
    );

    expect(AppConfig.apiKey, 'anon_test');
    expect(AppConfig.isConfigured, isTrue);
  });

  test('mendukung nama variabel Vite yang dipakai konfigurasi web', () {
    dotenv.loadFromString(
      envString: '''
VITE_SUPABASE_URL=https://lapak.supabase.co
VITE_SUPABASE_PUBLISHABLE_KEY=sb_publishable_test
''',
    );

    expect(AppConfig.supabaseUrl, 'https://lapak.supabase.co');
    expect(AppConfig.apiKey, 'sb_publishable_test');
    expect(AppConfig.isConfigured, isTrue);
  });
}
