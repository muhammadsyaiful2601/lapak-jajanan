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

  /// Seluruh pesanan untuk pemakai laporan transaksi.
  Future<List<Map<String, dynamic>>> fetchOrders() async {
    return _client.from('orders').select();
  }

  /// Pesanan selesai dan lunas beserta itemnya untuk laporan owner (FR-O05–O07).
  Future<List<Map<String, dynamic>>> fetchOwnerAnalyticsOrders() async {
    return _client
        .from('orders')
        .select(
          'order_status, payment_status, payment_method, order_type, '
          'subtotal_amount, order_items(menu_name, quantity, subtotal)',
        )
        .eq('order_status', 'SELESAI')
        .eq('payment_status', 'PAID')
        .order('created_at', ascending: false);
  }

  // ---------- M2: Lokasi operasional, tarif ongkir, ojek (FR-A16, FR-A17) ----------

  /// Daftar lokasi operasional beserta jam buka/tutupnya (FR-A16).
  Future<List<Map<String, dynamic>>> fetchLocations() async {
    return _client.from('locations').select().order('created_at');
  }

  /// Perbarui satu lokasi (jam operasional / status aktif), kembalikan baris
  /// terbaru agar state aplikasi disinkronkan dengan data server.
  Future<Map<String, dynamic>> updateLocation(
    String id,
    Map<String, dynamic> values,
  ) async {
    return _client.from('locations').update(values).eq('id', id).select().single();
  }

  /// Daftar tarif ongkir per zona (FR-A17), termasuk yang nonaktif agar
  /// admin tetap bisa mengaktifkan kembali zona lama.
  Future<List<Map<String, dynamic>>> fetchShippingRates() async {
    return _client.from('shipping_rates').select().order('fee');
  }

  /// Tambah atau perbarui tarif ongkir, kembalikan baris tersimpan.
  Future<Map<String, dynamic>> upsertShippingRate(
    Map<String, dynamic> values, {
    String? id,
  }) async {
    if (id == null) {
      return _client.from('shipping_rates').insert(values).select().single();
    }
    return _client
        .from('shipping_rates')
        .update(values)
        .eq('id', id)
        .select()
        .single();
  }

  /// Hapus zona tarif ongkir.
  Future<void> deleteShippingRate(String id) async {
    await _client.from('shipping_rates').delete().eq('id', id);
  }

  /// Daftar ojek langganan beserta saklar Online/Offline (FR-A17).
  Future<List<Map<String, dynamic>>> fetchOjekDrivers() async {
    return _client.from('ojek_drivers').select().order('created_at');
  }

  /// Tambah atau perbarui data ojek langganan, kembalikan baris tersimpan.
  Future<Map<String, dynamic>> upsertOjekDriver(
    Map<String, dynamic> values, {
    String? id,
  }) async {
    if (id == null) {
      return _client.from('ojek_drivers').insert(values).select().single();
    }
    return _client.from('ojek_drivers').update(values).eq('id', id).select().single();
  }

  /// Hapus ojek langganan dari daftar (pesanan lama tetap tersimpan).
  Future<void> deleteOjekDriver(String id) async {
    await _client.from('ojek_drivers').delete().eq('id', id);
  }
}
