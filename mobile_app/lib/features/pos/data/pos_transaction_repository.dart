import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/pos_transaction.dart';

/// Sumber data riwayat transaksi.
///
/// - Checkout POS disimpan di perangkat melalui [SharedPreferences] agar
///   riwayat tetap ada meski aplikasi ditutup.
/// - Bila Supabase dikonfigurasi, pesanan dari tabel `orders` + `order_items`
///   ikut dibaca dan digabung (read-only) supaya pesanan Web QR juga tampil.
/// - Perubahan lokal dan perubahan realtime Supabase dipancarkan lewat stream
///   yang sama sehingga halaman riwayat bisa menampilkan data terbaru.
final posTransactionRepositoryProvider = Provider<PosTransactionRepository>(
  (ref) => PosTransactionRepository(),
);

class PosTransactionRepository {
  static const _storageKey = 'pos_transactions_v1';
  static const _seedKey = 'pos_transactions_seeded_v1';
  static const _counterKey = 'pos_transactions_counter_v1';
  static const _remoteLimit = 300;

  final _controller = StreamController<List<PosTransaction>>.broadcast();
  List<PosTransaction> _cache = const [];
  Future<List<PosTransaction>>? _loading;
  RealtimeChannel? _realtimeChannel;
  bool _initialized = false;
  bool _realtimeStarted = false;
  Object? _lastRemoteError;

  List<PosTransaction> get cached => List.unmodifiable(_cache);

  Object? get lastRemoteError => _lastRemoteError;

  Stream<List<PosTransaction>> watch() {
    _ensureInitialized();
    return _controller.stream;
  }

  Future<List<PosTransaction>> refresh() async {
    _ensureInitialized();
    final running = _loading;
    if (running != null) return running;

    final future = _load();
    _loading = future;
    try {
      return await future;
    } finally {
      if (identical(_loading, future)) _loading = null;
    }
  }

  /// Nomor nota POS berikutnya. Angka disimpan agar nota tidak berulang
  /// setelah aplikasi ditutup, meski transaksi lama sudah dihapus.
  Future<int> nextOrderNumber() async {
    final preferences = await SharedPreferences.getInstance();
    await _seedIfNeeded(preferences);
    var next = preferences.getInt(_counterKey) ?? 42;
    for (final transaction in _readLocal(preferences)) {
      final orderNo = _parsePosOrderNo(transaction.invoiceNo);
      if (orderNo != null && orderNo >= next) next = orderNo + 1;
    }
    return next < 42 ? 42 : next;
  }

  Future<void> save(PosTransaction transaction) async {
    final preferences = await SharedPreferences.getInstance();
    final local = _readLocal(preferences)
      ..removeWhere(
        (item) =>
            item.id == transaction.id ||
            item.invoiceNo == transaction.invoiceNo,
      );
    local.insert(0, transaction);
    await _writeLocal(preferences, local);

    final orderNo = _parsePosOrderNo(transaction.invoiceNo);
    if (orderNo != null) {
      final current = preferences.getInt(_counterKey) ?? 0;
      if (orderNo >= current) {
        await preferences.setInt(_counterKey, orderNo + 1);
      }
    }

    await refresh();
  }

  /// Mengubah status transaksi lokal. Pesanan dari Supabase tidak diubah dari
  /// aplikasi ini agar tidak menimpa status pesanan pelanggan.
  Future<bool> updateStatus(
    String id,
    PosTransactionStatus status,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    final local = _readLocal(preferences);
    final index = local.indexWhere((item) => item.id == id);
    if (index < 0) return false;

    local[index] = local[index].copyWith(status: status);
    await _writeLocal(preferences, local);
    await refresh();
    return true;
  }

  /// Menambahkan data contoh untuk demo saat riwayat lokal masih kosong.
  Future<void> addDemoTransactions() async {
    final preferences = await SharedPreferences.getInstance();
    final local = _readLocal(preferences);
    final existingIds = local.map((item) => item.id).toSet();
    final demo = buildDemoPosTransactions()
        .where((item) => !existingIds.contains(item.id))
        .toList();
    local.addAll(demo);
    await _writeLocal(preferences, local);
    await refresh();
  }

  void _ensureInitialized() {
    if (_initialized) return;
    _initialized = true;
    unawaited(refresh());
    _startRealtime();
  }

  Future<List<PosTransaction>> _load() async {
    final preferences = await SharedPreferences.getInstance();
    await _seedIfNeeded(preferences);

    final local = _readLocal(preferences);
    final remote = await _readRemote();

    // Transaksi lokal diprioritaskan bila nomor nota sama.
    final merged = <String, PosTransaction>{};
    for (final transaction in [...remote, ...local]) {
      final key = transaction.invoiceNo.isNotEmpty
          ? transaction.invoiceNo
          : transaction.id;
      merged[key] = transaction;
    }

    final result = merged.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    _cache = result;
    if (_controller.hasListener) _controller.add(result);
    return result;
  }

  Future<void> _seedIfNeeded(SharedPreferences preferences) async {
    if (preferences.getBool(_seedKey) == true) return;
    if (preferences.getString(_storageKey) != null) {
      await preferences.setBool(_seedKey, true);
      return;
    }

    await _writeLocal(preferences, buildDemoPosTransactions());
    await preferences.setBool(_seedKey, true);
  }

  List<PosTransaction> _readLocal(SharedPreferences preferences) {
    final raw = preferences.getString(_storageKey);
    if (raw == null || raw.isEmpty) return [];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map>()
          .map((item) => PosTransaction.fromJson(
                Map<String, dynamic>.from(item),
              ))
          .toList();
    } catch (error, stackTrace) {
      debugPrint('Gagal membaca riwayat POS lokal: $error\n$stackTrace');
      return [];
    }
  }

  Future<void> _writeLocal(
    SharedPreferences preferences,
    List<PosTransaction> transactions,
  ) {
    final payload = jsonEncode(
      transactions.map((transaction) => transaction.toJson()).toList(),
    );
    return preferences.setString(_storageKey, payload);
  }

  Future<List<PosTransaction>> _readRemote() async {
    _lastRemoteError = null;
    if (!AppConfig.isConfigured) return const [];

    try {
      final client = Supabase.instance.client;
      final rawOrders = await client
          .from('orders')
          .select()
          .order('created_at', ascending: false)
          .limit(_remoteLimit);
      final rawItems = await client.from('order_items').select();

      final orders = _asRows(rawOrders);
      final items = _asRows(rawItems);

      final itemsByOrder = <String, List<PosTransactionItem>>{};
      for (final row in items) {
        final orderId = (row['order_id'] ?? '').toString();
        if (orderId.isEmpty) continue;
        itemsByOrder.putIfAbsent(orderId, () => []).add(
              PosTransactionItem(
                name: (row['menu_name'] ?? 'Item').toString(),
                variant: _toppingLabel(row['selected_toppings']),
                note: (row['item_note'] ?? '').toString(),
                qty: intValue(row['quantity'], fallback: 1),
                unitPrice: intValue(row['unit_price']),
                subtotal: intValue(row['subtotal']),
              ),
            );
      }

      return orders
          .map(
            (row) => _mapOrder(
              row,
              itemsByOrder[(row['id'] ?? '').toString()] ?? const [],
            ),
          )
          .toList();
    } catch (error) {
      _lastRemoteError = error;
      debugPrint('Gagal memuat pesanan Supabase: $error');
      return const [];
    }
  }

  PosTransaction _mapOrder(
    Map<String, dynamic> row,
    List<PosTransactionItem> items,
  ) {
    final source = PosTransactionSource.fromCode(
      (row['order_source'] ?? '').toString(),
    );
    final subtotal = intValue(row['subtotal_amount']);
    final shipping = intValue(row['shipping_fee']);
    final total = intValue(row['total_amount']);
    final tax = (total - subtotal - shipping).clamp(0, 1 << 31).toInt();
    final paid = (row['payment_status'] ?? '').toString() == 'PAID';

    return PosTransaction(
      id: (row['id'] ?? '').toString(),
      invoiceNo: (row['ticket_code'] ?? '').toString(),
      createdAt:
          DateTime.tryParse((row['created_at'] ?? '').toString())?.toLocal() ??
              DateTime.now(),
      cashierName:
          source == PosTransactionSource.pos ? 'Kasir POS' : 'Pesanan Online',
      customerName: (row['customer_name'] ?? '').toString(),
      paymentMethod: PosPaymentMethod.fromCode(
        (row['payment_method'] ?? '').toString(),
      ),
      status: paid
          ? PosTransactionStatus.lunas
          : PosTransactionStatus.tertunda,
      orderType: PosOrderType.fromCode(
        (row['order_type'] ?? '').toString(),
        posWalkIn: source == PosTransactionSource.pos,
      ),
      source: source,
      items: items,
      subtotal: subtotal,
      discount: 0,
      tax: tax,
      shippingFee: shipping,
      total: total,
      cashReceived: intValue(row['cash_received']),
      cashChange: intValue(row['cash_change']),
      note: '',
      isRemote: true,
    );
  }

  void _startRealtime() {
    if (_realtimeStarted || !AppConfig.isConfigured) return;
    _realtimeStarted = true;

    try {
      final client = Supabase.instance.client;
      _realtimeChannel = client
          .channel('pos-transaction-history')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'orders',
            callback: (_) => unawaited(refresh()),
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'order_items',
            callback: (_) => unawaited(refresh()),
          )
          .subscribe();
    } catch (error) {
      _lastRemoteError = error;
      debugPrint('Realtime riwayat POS tidak aktif: $error');
    }
  }

  void dispose() {
    unawaited(_controller.close());
    final channel = _realtimeChannel;
    if (channel != null && AppConfig.isConfigured) {
      unawaited(Supabase.instance.client.removeChannel(channel));
    }
  }
}

List<Map<String, dynamic>> _asRows(dynamic value) {
  if (value is! List) return const [];
  return value
      .whereType<Map>()
      .map((row) => Map<String, dynamic>.from(row))
      .toList();
}

int? _parsePosOrderNo(String invoiceNo) {
  final match = RegExp(r'#POS-(\d+)').firstMatch(invoiceNo);
  if (match == null) return null;
  return int.tryParse(match.group(1) ?? '');
}

String _toppingLabel(dynamic raw) {
  if (raw == null) return '';
  if (raw is List) {
    return raw
        .map((topping) {
          if (topping is String) return topping;
          if (topping is Map) {
            return (topping['name'] ??
                    topping['topping_name'] ??
                    topping['label'] ??
                    '')
                .toString();
          }
          return '';
        })
        .where((name) => name.isNotEmpty)
        .join(', ');
  }
  return raw.toString();
}
