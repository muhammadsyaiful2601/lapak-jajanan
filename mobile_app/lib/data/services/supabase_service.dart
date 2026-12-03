import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Satu-satunya akses ke Supabase dari aplikasi Flutter.
/// Kredensial dibaca dari `--dart-define`, bukan hardcode.
final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  if (!AppConfig.isConfigured) {
    throw StateError(
      'Supabase belum dikonfigurasi. Jalankan flutter run dengan '
      '--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...',
    );
  }
  return Supabase.instance.client;
});

final supabaseServiceProvider = Provider<SupabaseService>((ref) {
  return SupabaseService(ref.watch(supabaseClientProvider));
});

/// Helper untuk modul minggu berikutnya (pesanan realtime, laporan, dll).
class SupabaseService {
  const SupabaseService(this._client);

  final SupabaseClient _client;

  /// Stream pesanan untuk halaman admin (FR-A06, FR-P08).
  Stream<List<Map<String, dynamic>>> watchOrders() {
    return _client
        .from('orders')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false);
  }

  /// Pesanan dalam rentang tanggal untuk ringkasan penjualan owner.
  Future<List<Map<String, dynamic>>> fetchSalesOrders({
    required DateTime start,
    required DateTime endExclusive,
    String? locationId,
  }) async {
    final response = locationId == null
        ? await _client
              .from('orders')
              .select(
                'id, location_id, payment_status, subtotal_amount, '
                'shipping_fee, created_at',
              )
              .gte('created_at', start.toUtc().toIso8601String())
              .lt('created_at', endExclusive.toUtc().toIso8601String())
        : await _client
              .from('orders')
              .select(
                'id, location_id, payment_status, subtotal_amount, '
                'shipping_fee, created_at',
              )
              .gte('created_at', start.toUtc().toIso8601String())
              .lt('created_at', endExclusive.toUtc().toIso8601String())
              .eq('location_id', locationId);
    return List<Map<String, dynamic>>.from(response);
  }

  Future<List<Map<String, dynamic>>> fetchLocations() async {
    final response = await _client
        .from('locations')
        .select('id, name')
        .order('name');
    return List<Map<String, dynamic>>.from(response);
  }

  /// Seluruh pesanan untuk pemakai laporan transaksi.
  Future<List<Map<String, dynamic>>> fetchOrders() async {
    return _client.from('orders').select();
  }
}
