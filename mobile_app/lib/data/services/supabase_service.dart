import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/auth/admin_auth.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/core/logic/operational_logic.dart';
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

String newSupabaseIdempotencyKey(String scope) {
  final random = Random.secure().nextInt(1 << 32).toRadixString(16);
  return '$scope-${DateTime.now().microsecondsSinceEpoch}-$random';
}

/// Helper untuk modul minggu berikutnya (pesanan realtime, laporan, dll).
class SupabaseService {
  const SupabaseService(this._client);

  final SupabaseClient _client;

  Future<Map<String, dynamic>> startDriverAssignment({
    required String orderId,
    required String driverId,
    required String idempotencyKey,
  }) async {
    await _requireAdmin();
    final response = await _client.rpc(
      'start_driver_assignment',
      params: {
        'p_order_id': orderId,
        'p_driver_id': driverId,
        'p_idempotency_key': idempotencyKey,
      },
    );
    return _rpcMap(response);
  }

  Future<Map<String, dynamic>> respondDriverAssignment({
    required String orderId,
    required String driverId,
    required String response,
    required String idempotencyKey,
  }) async {
    await _requireAdmin();
    final rpcResponse = await _client.rpc(
      'respond_driver_assignment',
      params: {
        'p_order_id': orderId,
        'p_driver_id': driverId,
        'p_response': response,
        'p_idempotency_key': idempotencyKey,
      },
    );
    return _rpcMap(rpcResponse);
  }

  Future<Map<String, dynamic>> cancelDriverAssignment({
    required String orderId,
    String? assignmentId,
    required String idempotencyKey,
  }) async {
    await _requireAdmin();
    final response = await _client.rpc(
      'cancel_driver_assignment',
      params: {
        'p_order_id': orderId,
        'p_assignment_id': assignmentId,
        'p_idempotency_key': idempotencyKey,
      },
    );
    return _rpcMap(response);
  }

  Future<Map<String, dynamic>> transitionOrderStatus({
    required String orderId,
    required String nextStatus,
    String? rejectionReason,
    required String idempotencyKey,
  }) async {
    await _requireAdmin();
    final response = await _client.rpc(
      'transition_order_status',
      params: {
        'p_order_id': orderId,
        'p_next_status': nextStatus,
        'p_rejection_reason': rejectionReason,
        'p_idempotency_key': idempotencyKey,
      },
    );
    return _rpcMap(response);
  }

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

  /// Pesanan Web QR untuk halaman Admin/Kasir beserta itemnya.
  Future<List<Map<String, dynamic>>> fetchAdminOrders() async {
    await _requireAdmin();
    final response = await _client
        .from('orders')
        .select('*, order_items(*), driver_assignments(*)')
        .eq('order_source', 'WEB_QR')
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(response);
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
    return _client
        .from('locations')
        .update(values)
        .eq('id', id)
        .select()
        .single();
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
    await _requireAdmin();
    return _client.from('ojek_drivers').select().order('created_at');
  }

  /// Tambah atau perbarui data ojek langganan, kembalikan baris tersimpan.
  Future<Map<String, dynamic>> upsertOjekDriver(
    Map<String, dynamic> values, {
    String? id,
  }) async {
    await _requireAdmin();
    if (id != null && id.isEmpty) {
      throw ArgumentError('ID ojek tidak valid.');
    }
    final validatedValues = _validateOjekValues(values, isCreate: id == null);
    final whatsappNumber = validatedValues['whatsapp_number'];
    if (whatsappNumber is String) {
      await _ensureUniqueOjekWhatsapp(whatsappNumber, exceptId: id);
    }
    if (id == null) {
      return _client
          .from('ojek_drivers')
          .insert(validatedValues)
          .select()
          .single();
    }
    return _client
        .from('ojek_drivers')
        .update(validatedValues)
        .eq('id', id)
        .select()
        .single();
  }

  /// Hapus ojek langganan dari daftar (pesanan lama tetap tersimpan).
  Future<void> deleteOjekDriver(String id) async {
    await _requireAdmin();
    try {
      final deleted = await _client
          .from('ojek_drivers')
          .delete()
          .eq('id', id)
          .select('id')
          .maybeSingle();
      if (deleted == null) {
        throw StateError(
          'Ojek tidak ditemukan atau akses ditolak oleh kebijakan database.',
        );
      }
    } on PostgrestException catch (error) {
      final databaseCode = _databaseErrorCode(error);
      switch (databaseCode) {
        case '406':
          throw StateError('Ojek tidak ditemukan.');
        case '23503':
          throw StateError(
            'Ojek masih direferensikan oleh pesanan dan tidak dapat dihapus.',
          );
        case '42501':
        case '401':
        case '403':
          throw StateError(
            'Akses database ditolak. Periksa sesi admin dan kebijakan RLS.',
          );
        default:
          rethrow;
      }
    }
  }

  Future<void> _requireAdmin() async {
    final session = await _client.auth.getSession();
    if (session == null ||
        session.isExpired ||
        !hasAdminRole(session.user.appMetadata)) {
      throw StateError('Sesi admin diperlukan untuk mengakses data admin.');
    }
  }

  Map<String, dynamic> _validateOjekValues(
    Map<String, dynamic> values, {
    required bool isCreate,
  }) {
    const allowedFields = {
      'name',
      'whatsapp_number',
      'vehicle_plate',
      'is_online',
    };
    const requiredFields = {
      'name',
      'whatsapp_number',
      'vehicle_plate',
      'is_online',
    };

    if (values.isEmpty) {
      throw ArgumentError('Tidak ada perubahan data ojek.');
    }
    if (values.keys.any((field) => !allowedFields.contains(field))) {
      throw ArgumentError('Kolom ojek tidak didukung.');
    }
    if (isCreate && requiredFields.any((field) => !values.containsKey(field))) {
      throw ArgumentError('Field wajib ojek belum lengkap.');
    }

    final validated = Map<String, dynamic>.from(values);
    if (validated.containsKey('name')) {
      final name = validated['name'];
      if (name is! String || validateDriverName(name) != null) {
        throw ArgumentError('Nama ojek tidak valid.');
      }
    }
    if (validated.containsKey('whatsapp_number')) {
      final whatsappNumber = validated['whatsapp_number'];
      if (whatsappNumber is! String) {
        throw ArgumentError('Nomor WhatsApp tidak valid.');
      }
      final normalized = normalizeWhatsappNumber(whatsappNumber);
      if (validateWhatsappNumber(normalized) != null) {
        throw ArgumentError('Nomor WhatsApp tidak valid.');
      }
      validated['whatsapp_number'] = normalized;
    }
    if (validated.containsKey('vehicle_plate')) {
      final vehiclePlate = validated['vehicle_plate'];
      if (vehiclePlate is! String ||
          validateVehiclePlate(vehiclePlate) != null) {
        throw ArgumentError('Nomor kendaraan tidak valid.');
      }
    }
    if (validated.containsKey('is_online') && validated['is_online'] is! bool) {
      throw ArgumentError('Status online harus berupa boolean.');
    }
    return validated;
  }

  Future<void> _ensureUniqueOjekWhatsapp(
    String whatsappNumber, {
    String? exceptId,
  }) async {
    var query = _client
        .from('ojek_drivers')
        .select('id')
        .eq('whatsapp_number', whatsappNumber);
    if (exceptId != null) {
      query = query.neq('id', exceptId);
    }
    final existing = await query.maybeSingle();
    if (existing != null) {
      throw StateError(
        'Nomor WhatsApp $whatsappNumber sudah digunakan oleh ojek lain.',
      );
    }
  }

  Map<String, dynamic> _rpcMap(dynamic response) {
    if (response is Map<String, dynamic>) {
      if (response['success'] != true) {
        throw StateError(
          response['message']?.toString() ?? 'Operasi database gagal.',
        );
      }
      return response;
    }
    if (response is List && response.isNotEmpty && response.first is Map) {
      final map = Map<String, dynamic>.from(response.first as Map);
      if (map['success'] != true) {
        throw StateError(
          map['message']?.toString() ?? 'Operasi database gagal.',
        );
      }
      return map;
    }
    throw StateError('Respons Supabase RPC tidak valid.');
  }

  String? _databaseErrorCode(PostgrestException error) {
    try {
      final payload = jsonDecode(error.message);
      if (payload is Map<String, dynamic>) {
        final code = payload['code'];
        if (code is String) return code;
      }
    } on FormatException {
      // PostgREST can expose a plain-text message for non-JSON errors.
    }
    return error.code;
  }
}
