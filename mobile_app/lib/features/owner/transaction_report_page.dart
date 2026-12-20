import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/core/theme/owner_theme.dart';
import 'package:lapak_jajanan/data/services/supabase_service.dart';
import 'package:lapak_jajanan/utils/error_message_helper.dart';

class TransactionReportPage extends ConsumerStatefulWidget {
  const TransactionReportPage({super.key});

  @override
  ConsumerState<TransactionReportPage> createState() =>
      _TransactionReportPageState();
}

class _TransactionReportPageState extends ConsumerState<TransactionReportPage> {
  static final _currency = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  List<Map<String, dynamic>> _orders = const [];
  Map<String, dynamic>? _selectedOrder;
  String _searchText = '';
  String _selectedOrderType = 'Semua';
  bool _isLoading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_loadOrders);
  }

  Future<void> _loadOrders() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final orders = await ref.read(supabaseServiceProvider).fetchOrders();
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _selectedOrder = orders.isEmpty ? null : orders.first;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = friendlyErrorMessage(error);
        _isLoading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _filteredOrders {
    final query = _searchText.trim().toLowerCase();
    return _orders.where((order) {
      final source = (order['order_source'] ?? '').toString();
      final type = (order['order_type'] ?? '').toString();
      final orderType = source == 'POS_WALKIN' ? 'Walk-in' : type;
      final matchesType =
          _selectedOrderType == 'Semua' || orderType == _selectedOrderType;
      final matchesQuery =
          query.isEmpty ||
          (order['ticket_code'] ?? '').toString().toLowerCase().contains(query) ||
          (order['customer_name'] ?? '').toString().toLowerCase().contains(query);
      return matchesType && matchesQuery;
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final orders = _filteredOrders;
    final selected = _selectedOrder;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Laporan Seluruh Transaksi Penjualan',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Daftar pesanan yang dibaca langsung dari Supabase.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Muat ulang',
              onPressed: _isLoading ? null : _loadOrders,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 300,
              child: TextField(
                onChanged: (value) => setState(() => _searchText = value),
                decoration: const InputDecoration(
                  hintText: 'Cari nomor transaksi atau pelanggan',
                  prefixIcon: Icon(Icons.search_rounded, size: 18),
                ),
              ),
            ),
            DropdownButton<String>(
              value: _selectedOrderType,
              items: const [
                DropdownMenuItem(value: 'Semua', child: Text('Semua jenis')),
                DropdownMenuItem(value: 'DELIVERY', child: Text('Delivery')),
                DropdownMenuItem(value: 'PICKUP', child: Text('Pickup')),
                DropdownMenuItem(value: 'Walk-in', child: Text('Walk-in POS')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _selectedOrderType = value);
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_isLoading) const LinearProgressIndicator(),
        if (_loadError != null)
          Card(
            color: OwnerColors.errorContainer,
            child: ListTile(
              leading: const Icon(Icons.cloud_off_outlined),
              title: const Text('Transaksi gagal dimuat dari Supabase'),
              subtitle: Text(_loadError!),
              trailing: TextButton(
                onPressed: _isLoading ? null : _loadOrders,
                child: const Text('Coba lagi'),
              ),
            ),
          ),
        if (!_isLoading && _loadError == null && orders.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('Belum ada transaksi pada filter ini.')),
            ),
          ),
        if (orders.isNotEmpty)
          Card(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Nomor')),
                  DataColumn(label: Text('Pelanggan')),
                  DataColumn(label: Text('Jenis')),
                  DataColumn(label: Text('Pembayaran')),
                  DataColumn(label: Text('Status')),
                  DataColumn(label: Text('Total'), numeric: true),
                ],
                rows: [
                  for (final order in orders)
                    DataRow(
                      selected: order['id'] == selected?['id'],
                      onSelectChanged: (_) => setState(() => _selectedOrder = order),
                      cells: [
                        DataCell(Text((order['ticket_code'] ?? '-').toString())),
                        DataCell(Text((order['customer_name'] ?? '-').toString())),
                        DataCell(Text(_orderType(order))),
                        DataCell(Text((order['payment_method'] ?? '-').toString())),
                        DataCell(Text((order['order_status'] ?? '-').toString())),
                        DataCell(Text(_currency.format(_number(order['total_amount'])))),
                      ],
                    ),
                ],
              ),
            ),
          ),
        if (selected != null) ...[
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Rincian ${selected['ticket_code'] ?? '-'}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text('Dibuat: ${_date(selected['created_at'])}'),
                  Text('Gerai: ${_relatedName(selected['locations'])}'),
                  Text('Kasir/kurir: ${_relatedName(selected['ojek_drivers'])}'),
                  const Divider(),
                  for (final item in _items(selected['order_items']))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text((item['menu_name'] ?? 'Item').toString()),
                      subtitle: Text('Jumlah ${item['quantity'] ?? 0}'),
                      trailing: Text(_currency.format(_number(item['subtotal']))),
                    ),
                  Text('Subtotal: ${_currency.format(_number(selected['subtotal_amount']))}'),
                  Text('Ongkir: ${_currency.format(_number(selected['shipping_fee']))}'),
                  Text('Total: ${_currency.format(_number(selected['total_amount']))}'),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  String _orderType(Map<String, dynamic> order) =>
      order['order_source'] == 'POS_WALKIN'
          ? 'Walk-in POS'
          : (order['order_type'] ?? '-').toString();

  String _date(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '-';
    return DateFormat('dd MMM yyyy, HH:mm').format(date.toLocal());
  }

  String _relatedName(Object? value) {
    if (value is Map) return (value['name'] ?? '-').toString();
    if (value is List && value.isNotEmpty && value.first is Map) {
      return (value.first['name'] ?? '-').toString();
    }
    return '-';
  }

  List<Map<String, dynamic>> _items(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  num _number(Object? value) {
    if (value is num) return value;
    return num.tryParse(value?.toString() ?? '') ?? 0;
  }
}
