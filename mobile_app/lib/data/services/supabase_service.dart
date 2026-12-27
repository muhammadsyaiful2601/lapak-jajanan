import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/core/utils/ticket_code_generator.dart';
import 'package:lapak_jajanan/data/models/models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Satu-satunya akses ke Supabase dari aplikasi Flutter.
/// Kredensial dibaca dari `--dart-define`, bukan hardcode.
final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  if (!AppConfig.isConfigured) {
    throw StateError(
      'Supabase belum dikonfigurasi. Isi mobile_app/.env dengan '
      'SUPABASE_URL dan SUPABASE_PUBLISHABLE_KEY (atau awalan VITE_), '
      'atau berikan nilainya lewat --dart-define.',
    );
  }
  return Supabase.instance.client;
});

/// Service data untuk seluruh modul (katalog, lokasi, ojek, pesanan).
///
/// Semua method mengembalikan model pada `lib/data/models/` agar UI tidak
/// bergantung pada bentuk mentah `Map<String, dynamic>`.
final supabaseServiceProvider = Provider<SupabaseService>((ref) {
  return SupabaseService(ref.watch(supabaseClientProvider));
});

/// Helper untuk modul minggu berikutnya (pesanan realtime, laporan, dll).
class SupabaseService {
  const SupabaseService(this._client);

  final SupabaseClient _client;

  SupabaseClient get client => _client;

  // ---------------------------------------------------------------------------
  // Pesanan (orders & order_items)
  // ---------------------------------------------------------------------------

  /// Stream seluruh pesanan untuk dashboard admin (FR-A06, FR-A09).
  Stream<List<OrderModel>> watchOrders({int limit = 100}) {
    return _client
        .from('orders')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .limit(limit)
        .map(
          (rows) => rows
              .map((row) => OrderModel.fromMap(row))
              .toList(growable: false),
        );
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

  /// Stream satu pesanan berdasarkan kode tiket (FR-P08).
  ///
  /// Dipakai halaman tracking agar status berubah tanpa reload.
  Stream<OrderModel?> watchOrderByTicket(String ticketCode) {
    return _client
        .from('orders')
        .stream(primaryKey: ['id'])
        .eq('ticket_code', ticketCode)
        .map(
          (rows) => rows.isEmpty
              ? null
              : OrderModel.fromMap(Map<String, dynamic>.from(rows.first)),
        );
  }

  Future<OrderModel?> fetchOrderByTicket(String ticketCode) async {
    final row = await _client
        .from('orders')
        .select('*, ojek_drivers(*), order_items(*)')
        .eq('ticket_code', ticketCode)
        .maybeSingle();
    if (row == null) return null;
    return OrderModel.fromMap(Map<String, dynamic>.from(row));
  }

  /// Riwayat pesanan pelanggan berdasarkan nomor WhatsApp (FR-P10).
  Future<List<OrderModel>> fetchOrdersByWhatsapp(String whatsapp) async {
    final rows = await _client
        .from('orders')
        .select('*, ojek_drivers(*), order_items(*)')
        .eq('customer_whatsapp', whatsapp.trim())
        .order('created_at', ascending: false);
    return (rows as List)
        .whereType<Map>()
        .map((row) => OrderModel.fromMap(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  /// Seluruh pesanan untuk pemakai laporan transaksi.
  Future<List<Map<String, dynamic>>> fetchOrders() async {
    final rows = await _client
        .from('orders')
        .select('*, locations(name), ojek_drivers(name)');
    return (rows as List)
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  /// Pesanan terbaru untuk kartu "Transaksi Terkini" di dashboard owner.
  Future<List<Map<String, dynamic>>> fetchRecentOrders({int limit = 5}) async {
    final rows = await _client
        .from('orders')
        .select('*, locations(name)')
        .order('created_at', ascending: false)
        .limit(limit);
    return (rows as List)
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  /// Menu paling laris pada rentang tanggal (hanya pesanan berbayar).
  Future<List<Map<String, dynamic>>> fetchTopMenuItems({
    required DateTime start,
    required DateTime endExclusive,
    int limit = 5,
  }) async {
    final rows = await _client
        .from('order_items')
        .select(
          'menu_name, quantity, subtotal, '
          'orders!inner(payment_status, created_at)',
        )
        .eq('orders.payment_status', 'PAID')
        .gte('orders.created_at', start.toUtc().toIso8601String())
        .lt('orders.created_at', endExclusive.toUtc().toIso8601String());
    return (rows as List)
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  /// Buat pesanan baru beserta itemnya dan kembalikan kode tiketnya.
  ///
  /// Bila [order] tidak membawa kode tiket, generator `TKT-101` dipakai.
  Future<OrderModel> createOrder(
    OrderModel order, {
    List<OrderItemModel> items = const [],
  }) async {
    final ticketCode = order.ticketCode.trim().isEmpty
        ? await TicketCodeGenerator.generate(_client)
        : order.ticketCode;

    final payload = order.copyWith(ticketCode: ticketCode).toInsertMap();
    final inserted = await _client
        .from('orders')
        .insert(payload)
        .select('*, ojek_drivers(*), order_items(*)')
        .single();

    if (items.isNotEmpty) {
      final orderId = inserted['id'] as String;
      await _client
          .from('order_items')
          .insert(
            items
                .map((item) => item.copyWithOrderId(orderId).toInsertMap())
                .toList(growable: false),
          );

      // Ambil ulang agar model yang dikembalikan sudah memuat item pesanan.
      final refreshed = await _client
          .from('orders')
          .select('*, ojek_drivers(*), order_items(*)')
          .eq('id', orderId)
          .maybeSingle();
      if (refreshed != null) {
        return OrderModel.fromMap(Map<String, dynamic>.from(refreshed));
      }
    }

    return OrderModel.fromMap(Map<String, dynamic>.from(inserted));
  }

  /// Ubah status pesanan sekaligus mengisi timestamp tahap terkait (FR-A07).
  Future<void> updateOrderStatus(
    String orderId,
    OrderStatus status, {
    String? ojekId,
  }) async {
    final now = DateTime.now().toIso8601String();
    final payload = <String, dynamic>{
      'order_status': status.dbValue,
      'updated_at': now,
      'ojek_id': ?ojekId,
      if (status == OrderStatus.diproses) ...{
        'confirmed_at': now,
        'processed_at': now,
      },
      if (status == OrderStatus.diantar) 'delivered_at': now,
      if (status == OrderStatus.selesai) 'completed_at': now,
    };

    await _client.from('orders').update(payload).eq('id', orderId);
  }

  /// Hubungkan pesanan Delivery dengan ojek langganan (FR-A08).
  Future<void> assignOjek(String orderId, String ojekId) async {
    await _client
        .from('orders')
        .update({
          'ojek_id': ojekId,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', orderId);
  }

  /// Kode tiket berikutnya (`TKT-101`, dst.).
  Future<String> nextTicketCode() => TicketCodeGenerator.generate(_client);

  // ---------------------------------------------------------------------------
  // Master menu (FR-A02 – FR-A05)
  // ---------------------------------------------------------------------------

  Future<List<MenuModel>> fetchMenus() async {
    final rows = await _client
        .from('menus')
        .select('*, categories(name), menu_toppings(*)')
        .order('name');
    return (rows as List)
        .whereType<Map>()
        .map((row) => MenuModel.fromMap(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  /// Stream katalog agar perubahan stok langsung tampil (FR-A05).
  Stream<List<MenuModel>> watchMenus() {
    return _client
        .from('menus')
        .stream(primaryKey: ['id'])
        .order('name')
        .map(
          (rows) =>
              rows.map((row) => MenuModel.fromMap(row)).toList(growable: false),
        );
  }

  Future<void> setMenuAvailability(String menuId, bool isAvailable) async {
    await _client
        .from('menus')
        .update({
          'is_available': isAvailable,
          if (isAvailable) 'is_deleted': false,
        })
        .eq('id', menuId);
  }

  Future<void> setMenuAvailabilityByName(
    String menuName,
    bool isAvailable,
  ) async {
    await _client
        .from('menus')
        .update({
          'is_available': isAvailable,
          if (isAvailable) 'is_deleted': false,
        })
        .eq('name', menuName);
  }

  Future<List<MenuCategoryModel>> fetchCategories() async {
    final rows = await _client.from('categories').select().order('sort_order');
    return (rows as List)
        .whereType<Map>()
        .map((row) => MenuCategoryModel.fromMap(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  Future<List<MenuToppingModel>> fetchToppings({String? menuId}) async {
    var query = _client.from('menu_toppings').select();
    if (menuId != null) {
      query = query.eq('menu_id', menuId);
    }
    final rows = await query;
    return (rows as List)
        .whereType<Map>()
        .map((row) => MenuToppingModel.fromMap(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  // ---------------------------------------------------------------------------
  // Lokasi & ojek langganan (FR-A16, FR-A17)
  // ---------------------------------------------------------------------------

  Future<List<LocationModel>> fetchLocationModels() async {
    final rows = await _client.from('locations').select().order('name');
    return (rows as List)
        .whereType<Map>()
        .map((row) => LocationModel.fromMap(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  Stream<List<LocationModel>> watchLocations() {
    return _client
        .from('locations')
        .stream(primaryKey: ['id'])
        .order('name')
        .map(
          (rows) => rows
              .map((row) => LocationModel.fromMap(row))
              .toList(growable: false),
        );
  }

  Future<void> updateLocationOperation(
    String locationName, {
    required bool isOpen,
    required String openTime,
    required String closeTime,
    String? address,
  }) async {
    await _client
        .from('locations')
        .update({
          'is_open': isOpen,
          'open_time': openTime,
          'close_time': closeTime,
          'address': ?address,
        })
        .eq('name', locationName);
  }

  Future<List<OjekDriverModel>> fetchOjekDriverModels() async {
    final rows = await _client.from('ojek_drivers').select().order('name');
    return (rows as List)
        .whereType<Map>()
        .map((row) => OjekDriverModel.fromMap(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  /// Daftar ojek yang siap ditugaskan (online & tidak sibuk).
  Future<List<OjekDriverModel>> fetchAvailableOjekDrivers() async {
    final rows = await _client
        .from('ojek_drivers')
        .select()
        .eq('is_online', true)
        .eq('is_busy', false)
        .order('name');
    return (rows as List)
        .whereType<Map>()
        .map((row) => OjekDriverModel.fromMap(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  Stream<List<OjekDriverModel>> watchOjekDrivers() {
    return _client
        .from('ojek_drivers')
        .stream(primaryKey: ['id'])
        .order('name')
        .map(
          (rows) => rows
              .map((row) => OjekDriverModel.fromMap(row))
              .toList(growable: false),
        );
  }

  Future<OjekDriverModel?> fetchOjekDriver(String id) async {
    final row = await _client
        .from('ojek_drivers')
        .select()
        .eq('id', id)
        .maybeSingle();
    if (row == null) return null;
    return OjekDriverModel.fromMap(Map<String, dynamic>.from(row));
  }

  Future<void> setOjekAvailability(
    String id, {
    bool? isOnline,
    bool? isBusy,
  }) async {
    await _client
        .from('ojek_drivers')
        .update({'is_online': ?isOnline, 'is_busy': ?isBusy})
        .eq('id', id);
  }

  /// Pesanan selesai dan lunas beserta itemnya untuk laporan owner (FR-O05–O07).
  Future<List<Map<String, dynamic>>> fetchOwnerAnalyticsOrders() async {
    final rows = await _client
        .from('orders')
        .select(
          'order_status, payment_status, payment_method, order_type, '
          'subtotal_amount, order_items(menu_name, quantity, subtotal)',
        )
        .eq('order_status', 'SELESAI')
        .eq('payment_status', 'PAID')
        .order('created_at', ascending: false);
    return (rows as List)
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  // ---------- M2: Lokasi operasional, tarif ongkir, ojek (FR-A16, FR-A17) ----------

  /// Daftar lokasi operasional beserta jam buka/tutupnya (FR-A16).
  Future<List<Map<String, dynamic>>> fetchLocations() async {
    return _client.from('locations').select().order('created_at');
  }

  /// Tambah lokasi operasional baru, kembalikan baris tersimpan.
  Future<Map<String, dynamic>> insertLocation(
    Map<String, dynamic> values,
  ) async {
    return _client.from('locations').insert(values).select().single();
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

  /// Hapus lokasi operasional dari tabel `locations` (hard delete).
  Future<void> deleteLocation(String id) async {
    await _client.from('locations').delete().eq('id', id);
  }

  /// Hitung jumlah pesanan yang merujuk pada lokasi [locationId].
  /// Digunakan sebelum hapus lokasi agar tidak melanggar batasan foreign key.
  Future<int> countOrdersByLocation(String locationId) async {
    final rows = await _client
        .from('orders')
        .select('id')
        .eq('location_id', locationId);
    return (rows as List).length;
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
    return _client
        .from('ojek_drivers')
        .update(values)
        .eq('id', id)
        .select()
        .single();
  }

  /// Hapus ojek langganan dari daftar (pesanan lama tetap tersimpan).
  Future<void> deleteOjekDriver(String id) async {
    await _client.from('ojek_drivers').delete().eq('id', id);
  }

  // ---------- Pengaturan toko (store_settings) — ongkir per kilometer ----------

  /// Muat satu baris store_settings (id=1) yang berisi pengaturan ongkir per km.
  /// Mengembalikan null jika baris belum ada.
  Future<Map<String, dynamic>?> fetchStoreSettings() async {
    final rows = await _client
        .from('store_settings')
        .select()
        .eq('id', 1)
        .maybeSingle();
    return rows;
  }

  /// Perbarui pengaturan ongkir per kilometer pada store_settings (id=1).
  Future<Map<String, dynamic>> updateStoreSettings(
    Map<String, dynamic> values,
  ) async {
    return _client
        .from('store_settings')
        .upsert({'id': 1, ...values})
        .select()
        .single();
  }
}

extension OrderItemModelX on OrderItemModel {
  /// Salin item dengan `order_id` hasil insert pesanan.
  OrderItemModel copyWithOrderId(String orderId) {
    return OrderItemModel(
      id: id,
      orderId: orderId,
      menuId: menuId,
      menuName: menuName,
      selectedToppings: selectedToppings,
      quantity: quantity,
      unitPrice: unitPrice,
      subtotal: subtotal,
      itemNote: itemNote,
    );
  }
}
