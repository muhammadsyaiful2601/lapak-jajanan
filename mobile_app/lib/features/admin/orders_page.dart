import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/core/logic/driver_assignment_logic.dart';
import 'package:lapak_jajanan/core/logic/operational_logic.dart';
import 'package:lapak_jajanan/core/theme/pos_app_colors.dart';
import 'package:lapak_jajanan/data/services/supabase_service.dart';
import 'package:lapak_jajanan/data/models/admin_settings.dart';
import 'package:lapak_jajanan/features/admin/models/online_order_model.dart';
import 'package:lapak_jajanan/features/shared/widgets/admin_widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _rupiahFormatter = NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp ',
  decimalDigits: 0,
);

String _formatRupiah(int amount) => _rupiahFormatter.format(amount);
String _formatStepTime(DateTime timestamp) =>
    formatWibTime(timestamp).replaceFirst(' WIB', '');

enum _OrderTypeFilter { all, delivery, pickup }

enum _PaymentFilter { all, qris, cash }

enum _DriverResponseStatus { waiting, accepted, rejected, cancelled }

typedef StartDriverAssignmentAction = Future<Map<String, dynamic>> Function(
  String orderId,
  String driverId,
  String idempotencyKey,
);
typedef RespondDriverAssignmentAction = Future<Map<String, dynamic>> Function(
  String orderId,
  String driverId,
  String response,
  String idempotencyKey,
);
typedef CancelDriverAssignmentAction = Future<Map<String, dynamic>> Function(
  String orderId,
  String? assignmentId,
  String idempotencyKey,
);
typedef TransitionOrderStatusAction = Future<Map<String, dynamic>> Function(
  String orderId,
  String status,
  String? rejectionReason,
  String idempotencyKey,
);

class OrdersPage extends StatefulWidget {
  const OrdersPage({
    super.key,
    this.loadOrders,
    this.loadDrivers,
    this.startDriverAssignment,
    this.respondDriverAssignment,
    this.cancelDriverAssignment,
    this.transitionOrderStatus,
  });

  final Future<List<OnlineOrder>> Function()? loadOrders;
  final Future<List<OjekDriverSetting>> Function()? loadDrivers;
  final StartDriverAssignmentAction? startDriverAssignment;
  final RespondDriverAssignmentAction? respondDriverAssignment;
  final CancelDriverAssignmentAction? cancelDriverAssignment;
  final TransitionOrderStatusAction? transitionOrderStatus;

  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  static const _supabaseNotConfiguredMessage =
      'Supabase belum dikonfigurasi. Data pesanan tidak dimuat.';

  final TextEditingController _searchController = TextEditingController();
  List<OnlineOrder> _orders = const [];
  List<OjekDriverSetting> _drivers = const [];
  late DateTime _lastRefreshedAt;
  Timer? _refreshTimer;
  OnlineOrderStatus? _statusFilter;
  _OrderTypeFilter _typeFilter = _OrderTypeFilter.all;
  _PaymentFilter _paymentFilter = _PaymentFilter.all;
  String _searchQuery = '';
  bool _soundEnabled = true;
  bool _isLoading = false;
  String? _loadError;

  bool get _usesSupabase => widget.loadOrders != null || AppConfig.isConfigured;

  @override
  void initState() {
    super.initState();
    _lastRefreshedAt = DateTime.now();
    if (_usesSupabase) {
      _isLoading = true;
      unawaited(_loadSupabaseOrders());
    } else {
      _loadError = _supabaseNotConfiguredMessage;
    }
    if (_usesSupabase) {
      _refreshTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => unawaited(_loadSupabaseOrders()),
      );
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadSupabaseOrders({bool notify = false}) async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final ordersFuture = widget.loadOrders != null
          ? widget.loadOrders!()
          : _fetchSupabaseOrders();
      final driversFuture = widget.loadDrivers != null
          ? widget.loadDrivers!()
          : _fetchSupabaseDrivers();
      final results = await Future.wait([ordersFuture, driversFuture]);
      final orders = results[0] as List<OnlineOrder>;
      final drivers = results[1] as List<OjekDriverSetting>;
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _drivers = drivers;
        _isLoading = false;
        _lastRefreshedAt = DateTime.now();
      });
      if (notify && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Daftar pesanan diperbarui.')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = error.toString();
      });
      if (notify && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Gagal memuat pesanan: $error')));
      }
    }
  }

  Future<List<OnlineOrder>> _fetchSupabaseOrders() async {
    final rows = await SupabaseService(Supabase.instance.client)
        .fetchAdminOrders();
    return rows.map(OnlineOrder.fromMap).toList(growable: false);
  }

  Future<List<OjekDriverSetting>> _fetchSupabaseDrivers() async {
    final rows = await SupabaseService(Supabase.instance.client)
        .fetchOjekDrivers();
    return rows.map(OjekDriverSetting.fromMap).toList(growable: false);
  }

  Future<List<OjekDriverSetting>> _reloadDrivers() {
    return widget.loadDrivers != null
        ? widget.loadDrivers!()
        : _fetchSupabaseDrivers();
  }

  String _requirePersistentOrderId(OnlineOrder order) {
    final id = order.id;
    if (id == null || id.isEmpty) {
      throw StateError('ID pesanan Supabase tidak tersedia.');
    }
    return id;
  }

  Map<String, dynamic> _requireSuccessfulRpc(Map<String, dynamic> result) {
    if (result['success'] != true) {
      throw StateError('Supabase tidak mengonfirmasi operasi berhasil.');
    }
    return result;
  }

  Future<Map<String, dynamic>> _startDriverAssignment(
    OnlineOrder order,
    String driverId,
    String idempotencyKey,
  ) async {
    final orderId = _requirePersistentOrderId(order);
    final action = widget.startDriverAssignment;
    final result = action == null
        ? AppConfig.isConfigured
              ? await SupabaseService(Supabase.instance.client)
                    .startDriverAssignment(
                      orderId: orderId,
                      driverId: driverId,
                      idempotencyKey: idempotencyKey,
                    )
              : throw StateError('Supabase belum dikonfigurasi.')
        : await action(orderId, driverId, idempotencyKey);
    _requireSuccessfulRpc(result);
    if (action == null && AppConfig.isConfigured) {
      await _loadSupabaseOrders();
    }
    return result;
  }

  Future<Map<String, dynamic>> _respondDriverAssignment(
    OnlineOrder order,
    String driverId,
    String response,
    String idempotencyKey,
  ) async {
    final orderId = _requirePersistentOrderId(order);
    final action = widget.respondDriverAssignment;
    final result = action == null
        ? AppConfig.isConfigured
              ? await SupabaseService(Supabase.instance.client)
                    .respondDriverAssignment(
                      orderId: orderId,
                      driverId: driverId,
                      response: response,
                      idempotencyKey: idempotencyKey,
                    )
              : throw StateError('Supabase belum dikonfigurasi.')
        : await action(orderId, driverId, response, idempotencyKey);
    _requireSuccessfulRpc(result);
    if (action == null && AppConfig.isConfigured) {
      await _loadSupabaseOrders();
    }
    return result;
  }

  Future<Map<String, dynamic>> _cancelDriverAssignment(
    OnlineOrder order,
    String? assignmentId,
    String idempotencyKey,
  ) async {
    final orderId = _requirePersistentOrderId(order);
    final action = widget.cancelDriverAssignment;
    final result = action == null
        ? AppConfig.isConfigured
              ? await SupabaseService(Supabase.instance.client)
                    .cancelDriverAssignment(
                      orderId: orderId,
                      assignmentId: assignmentId,
                      idempotencyKey: idempotencyKey,
                    )
              : throw StateError('Supabase belum dikonfigurasi.')
        : await action(orderId, assignmentId, idempotencyKey);
    _requireSuccessfulRpc(result);
    if (action == null && AppConfig.isConfigured) {
      await _loadSupabaseOrders();
    }
    return result;
  }

  Future<Map<String, dynamic>> _transitionOrderStatus(
    OnlineOrder order,
    String status,
    String? rejectionReason,
    String idempotencyKey,
  ) async {
    final orderId = _requirePersistentOrderId(order);
    final action = widget.transitionOrderStatus;
    final result = action == null
        ? AppConfig.isConfigured
              ? await SupabaseService(Supabase.instance.client)
                    .transitionOrderStatus(
                      orderId: orderId,
                      nextStatus: status,
                      rejectionReason: rejectionReason,
                      idempotencyKey: idempotencyKey,
                    )
              : throw StateError('Supabase belum dikonfigurasi.')
        : await action(orderId, status, rejectionReason, idempotencyKey);
    _requireSuccessfulRpc(result);
    if (action == null && AppConfig.isConfigured) {
      await _loadSupabaseOrders();
      if (_loadError == null) {
        final refreshedOrder = _orders
            .where((candidate) => candidate.id == orderId)
            .firstOrNull;
        if (refreshedOrder != null) {
          final refreshedStatus = switch (refreshedOrder.status) {
            OnlineOrderStatus.menungguKonfirmasi => 'MENUNGGU_KONFIRMASI',
            OnlineOrderStatus.diproses => 'DIPROSES',
            OnlineOrderStatus.diantar => 'DIANTAR',
            OnlineOrderStatus.selesai => 'SELESAI',
            OnlineOrderStatus.ditolak => 'DITOLAK',
          };
          return {
            ...result,
            'order_status': refreshedStatus,
            '_updated_order': refreshedOrder,
          };
        }
      }
    }
    return result;
  }

  Future<void> _refreshNow() async {
    if (!_usesSupabase) return;
    await _loadSupabaseOrders(notify: true);
  }

  List<OnlineOrder> get _visibleOrders {
    final query = _searchQuery.trim().toLowerCase();
    final phoneQuery = query.replaceAll(RegExp(r'\D'), '');
    return _orders.where((order) {
      final matchesStatus =
          _statusFilter == null || order.status == _statusFilter;
      final matchesType = switch (_typeFilter) {
        _OrderTypeFilter.all => true,
        _OrderTypeFilter.delivery => order.type == OnlineOrderType.delivery,
        _OrderTypeFilter.pickup => order.type == OnlineOrderType.pickup,
      };
      final matchesPayment = switch (_paymentFilter) {
        _PaymentFilter.all => true,
        _PaymentFilter.qris => order.paymentMethod == OnlinePaymentMethod.qris,
        _PaymentFilter.cash => order.paymentMethod == OnlinePaymentMethod.cash,
      };
      final matchesQuery =
          query.isEmpty ||
          order.orderNumber.toLowerCase().contains(query) ||
          order.customerName.toLowerCase().contains(query) ||
          order.whatsappNumber.toLowerCase().contains(query) ||
          (phoneQuery.isNotEmpty &&
              order.whatsappNumber
                  .replaceAll(RegExp(r'\D'), '')
                  .contains(phoneQuery));
      return matchesStatus && matchesType && matchesPayment && matchesQuery;
    }).toList();
  }

  int _countForStatus(OnlineOrderStatus status) =>
      _orders.where((order) => order.status == status).length;

  List<OnlineOrder> get _completedToday {
    final now = _toWib(DateTime.now());
    return _orders.where((order) {
      final completedAt = order.timestamps.completedAt;
      if (completedAt == null) return false;
      final completedDate = _toWib(completedAt);
      return completedDate.year == now.year &&
          completedDate.month == now.month &&
          completedDate.day == now.day;
    }).toList();
  }

  DateTime _toWib(DateTime value) =>
      value.toUtc().add(const Duration(hours: 7));

  void _updateOrder(OnlineOrder updatedOrder) {
    setState(() {
      final index = _orders.indexWhere(
        (order) => order.orderNumber == updatedOrder.orderNumber,
      );
      if (index >= 0) {
        _orders[index] = updatedOrder;
      }
    });
  }

  void _showOrderDetail(OnlineOrder order) {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Tutup detail pesanan',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (context, animation, secondaryAnimation) => Align(
        alignment: Alignment.centerRight,
        child: _OrderDetailDrawer(
          order: order,
          drivers: _drivers,
          onOrderChanged: _updateOrder,
          refreshDrivers: widget.loadDrivers != null || AppConfig.isConfigured
              ? _reloadDrivers
              : null,
          startDriverAssignment: _startDriverAssignment,
          respondDriverAssignment: _respondDriverAssignment,
          cancelDriverAssignment: _cancelDriverAssignment,
          transitionOrderStatus: _transitionOrderStatus,
        ),
      ),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final completedToday = _completedToday;
    final completedRevenue = completedToday.fold<int>(
      0,
      (total, order) => total + order.totalPayment,
    );

    return ListView(
      padding: const EdgeInsets.all(22),
      children: [
        _buildHeader(),
        const SizedBox(height: 18),
        _buildMetrics(completedToday.length, completedRevenue),
        const SizedBox(height: 8),
        _buildFilters(),
        const SizedBox(height: 8),
        _buildOrdersTable(),
      ],
    );
  }

  Widget _buildHeader() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final titleWidth = constraints.maxWidth >= 700
            ? 580.0
            : constraints.maxWidth;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: titleWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'OPERASIONAL ONLINE',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: AdminColors.primary,
                              letterSpacing: 1.1,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Pesanan Pelanggan Online',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              color: AdminColors.text,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ],
                  ),
                ),
                const _LiveFeedBadge(),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Pantau pesanan masuk, proses dapur, pengiriman, dan pembayaran '
              'pelanggan dalam satu tampilan.',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AdminColors.muted),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  key: const Key('order-sound-toggle'),
                  onPressed: () =>
                      setState(() => _soundEnabled = !_soundEnabled),
                  icon: Icon(
                    _soundEnabled ? Icons.volume_up_outlined : Icons.volume_off,
                    size: 18,
                  ),
                  label: Text(
                    'Suara Notifikasi: ${_soundEnabled ? 'Nyala' : 'Mati'}',
                  ),
                ),
                FilledButton.icon(
                  key: const Key('order-refresh'),
                  onPressed: _usesSupabase ? _refreshNow : null,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Segarkan Sekarang'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AdminColors.primary,
                    foregroundColor: Colors.white,
                  ),
                ),
                if (_usesSupabase)
                  Text(
                    'Terakhir diperbarui ${formatWibTime(_lastRefreshedAt)}',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: AdminColors.muted),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildMetrics(int completedCount, int completedRevenue) {
    final metrics = [
      _OrderMetric(
        label: 'Menunggu Konfirmasi',
        value: '${_countForStatus(OnlineOrderStatus.menungguKonfirmasi)}',
        badge: 'Perlu Tindakan',
        icon: Icons.notifications_active_outlined,
        color: AdminColors.red,
        background: AdminColors.redSoft,
      ),
      _OrderMetric(
        label: 'Sedang Diproses Dapur',
        value: '${_countForStatus(OnlineOrderStatus.diproses)}',
        badge: 'Est. 12 mnt',
        icon: Icons.soup_kitchen_outlined,
        color: AdminColors.primary,
        background: const Color(0xFFF5DBCD),
      ),
      _OrderMetric(
        label: 'Sedang Diantar Kurir',
        value: '${_countForStatus(OnlineOrderStatus.diantar)}',
        badge: 'Grab • Kurir Resto',
        icon: Icons.delivery_dining_outlined,
        color: AdminColors.green,
        background: AdminColors.greenSoft,
      ),
      _OrderMetric(
        label: 'Selesai Hari Ini',
        value: '$completedCount',
        badge: _formatRupiah(completedRevenue),
        icon: Icons.task_alt_outlined,
        color: AdminColors.green,
        background: AdminColors.greenSoft,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 12.0;
        final columns = constraints.maxWidth >= 1120
            ? 4
            : constraints.maxWidth >= 600
            ? 2
            : 1;
        final cardWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (var index = 0; index < metrics.length; index++)
              SizedBox(
                key: Key('order-metric-$index'),
                width: cardWidth,
                child: _OrderMetricCard(metric: metrics[index]),
              ),
          ],
        );
      },
    );
  }

  Widget _buildFilters() {
    final filters = <(String, OnlineOrderStatus?)>[
      ('Semua', null),
      ('Menunggu Konfirmasi', OnlineOrderStatus.menungguKonfirmasi),
      ('Diproses', OnlineOrderStatus.diproses),
      ('Diantar', OnlineOrderStatus.diantar),
      ('Selesai', OnlineOrderStatus.selesai),
    ];

    return AdminSectionCard(
      title: 'Filter & Pencarian',
      subtitle:
          'Cari pesanan berdasarkan nomor, nama pelanggan, atau WhatsApp.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, status) in filters)
                ChoiceChip(
                  key: Key('order-filter-${status?.name ?? 'all'}'),
                  label: Text(
                    '$label · ${status == null ? _orders.length : _countForStatus(status)}',
                  ),
                  selected: _statusFilter == status,
                  onSelected: (_) => setState(() => _statusFilter = status),
                  selectedColor: AdminColors.primary,
                  labelStyle: TextStyle(
                    color: _statusFilter == status
                        ? Colors.white
                        : AdminColors.text,
                    fontWeight: FontWeight.w600,
                  ),
                  side: BorderSide(
                    color: _statusFilter == status
                        ? AdminColors.primary
                        : AdminColors.border,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final fields = [
                Expanded(child: _buildSearchField()),
                SizedBox(
                  width: constraints.maxWidth < 800
                      ? constraints.maxWidth
                      : 250,
                  child: _buildTypeDropdown(),
                ),
                SizedBox(
                  width: constraints.maxWidth < 800
                      ? constraints.maxWidth
                      : 240,
                  child: _buildPaymentDropdown(),
                ),
              ];
              if (constraints.maxWidth < 800) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildSearchField(),
                    const SizedBox(height: 10),
                    _buildTypeDropdown(),
                    const SizedBox(height: 10),
                    _buildPaymentDropdown(),
                  ],
                );
              }
              return Row(
                children: [
                  fields[0],
                  const SizedBox(width: 10),
                  fields[1],
                  const SizedBox(width: 10),
                  fields[2],
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return TextField(
      key: const Key('online-order-search'),
      controller: _searchController,
      onChanged: (value) => setState(() => _searchQuery = value),
      decoration: InputDecoration(
        hintText: 'Cari nomor pesanan, nama, atau nomor WhatsApp',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _searchQuery.isEmpty
            ? null
            : IconButton(
                tooltip: 'Hapus pencarian',
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
                icon: const Icon(Icons.close),
              ),
      ),
    );
  }

  Widget _buildTypeDropdown() {
    return DropdownButtonFormField<_OrderTypeFilter>(
      key: const Key('order-type-filter'),
      initialValue: _typeFilter,
      decoration: const InputDecoration(labelText: 'Jenis Pesanan'),
      items: const [
        DropdownMenuItem(
          value: _OrderTypeFilter.all,
          child: Text('Semua Jenis'),
        ),
        DropdownMenuItem(
          value: _OrderTypeFilter.delivery,
          child: Text('Delivery Saja'),
        ),
        DropdownMenuItem(
          value: _OrderTypeFilter.pickup,
          child: Text('Pickup Saja'),
        ),
      ],
      onChanged: (value) {
        if (value != null) setState(() => _typeFilter = value);
      },
    );
  }

  Widget _buildPaymentDropdown() {
    return DropdownButtonFormField<_PaymentFilter>(
      key: const Key('order-payment-filter'),
      initialValue: _paymentFilter,
      decoration: const InputDecoration(labelText: 'Metode Bayar'),
      items: const [
        DropdownMenuItem(
          value: _PaymentFilter.all,
          child: Text('Semua Metode'),
        ),
        DropdownMenuItem(value: _PaymentFilter.qris, child: Text('QRIS')),
        DropdownMenuItem(value: _PaymentFilter.cash, child: Text('Cash')),
      ],
      onChanged: (value) {
        if (value != null) setState(() => _paymentFilter = value);
      },
    );
  }

  Widget _buildOrdersTable() {
    final orders = _visibleOrders;
    return AdminSectionCard(
      title: 'Daftar Pesanan Pelanggan',
      subtitle: '${orders.length} pesanan ditampilkan',
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
      child: _isLoading
          ? const _LoadingOrders()
          : _loadError != null
          ? _OrdersLoadError(
              message: _loadError!,
              onRetry: _usesSupabase ? _refreshNow : null,
            )
          : orders.isEmpty
          ? const _EmptyOrders()
          : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 46,
                dataRowMinHeight: 68,
                dataRowMaxHeight: 84,
                horizontalMargin: 12,
                columnSpacing: 20,
                headingTextStyle: const TextStyle(
                  color: AdminColors.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
                columns: const [
                  DataColumn(label: Text('No. Pesanan')),
                  DataColumn(label: Text('Waktu Masuk')),
                  DataColumn(label: Text('Pelanggan & Kontak')),
                  DataColumn(label: Text('Jenis Pesanan')),
                  DataColumn(label: Text('Total Bayar'), numeric: true),
                  DataColumn(label: Text('Metode & Status Bayar')),
                  DataColumn(label: Text('Status Pesanan')),
                  DataColumn(label: Text('')),
                ],
                rows: [
                  for (final order in orders)
                    DataRow(
                      color: WidgetStateProperty.resolveWith(
                        (states) =>
                            order.status == OnlineOrderStatus.menungguKonfirmasi
                            ? PosAppColors.primaryFixed.withValues(alpha: 0.2)
                            : null,
                      ),
                      cells: [
                        DataCell(_orderNumberCell(order)),
                        DataCell(_orderTimeCell(order)),
                        DataCell(_customerCell(order)),
                        DataCell(_OrderTypeBadge(type: order.type)),
                        DataCell(
                          Text(
                            _formatRupiah(order.totalPayment),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        DataCell(Text(order.paymentLabel)),
                        DataCell(_OrderStatusBadge(order: order)),
                        DataCell(
                          TextButton(
                            key: Key('order-detail-${order.orderNumber}'),
                            onPressed: () => _showOrderDetail(order),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('Detail'),
                                SizedBox(width: 3),
                                Icon(Icons.chevron_right, size: 18),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
    );
  }

  Widget _orderNumberCell(OnlineOrder order) {
    return SizedBox(
      width: 125,
      child: Row(
        children: [
          if (order.status == OnlineOrderStatus.menungguKonfirmasi) ...[
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: AdminColors.primary,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 7),
          ],
          Flexible(
            child: Text(
              order.orderNumber,
              style: const TextStyle(
                color: AdminColors.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _orderTimeCell(OnlineOrder order) {
    return SizedBox(
      width: 120,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            formatWibTime(order.timestamps.createdAt),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 3),
          Text(
            formatRelativeDuration(
              order.timestamps.createdAt,
              now: _lastRefreshedAt,
            ),
            style: const TextStyle(color: AdminColors.muted, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _customerCell(OnlineOrder order) {
    return SizedBox(
      width: 160,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            order.customerName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 3),
          Text(
            order.whatsappNumber,
            style: const TextStyle(color: AdminColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _OrderMetric {
  const _OrderMetric({
    required this.label,
    required this.value,
    required this.badge,
    required this.icon,
    required this.color,
    required this.background,
  });

  final String label;
  final String value;
  final String badge;
  final IconData icon;
  final Color color;
  final Color background;
}

class _OrderMetricCard extends StatelessWidget {
  const _OrderMetricCard({required this.metric});

  final _OrderMetric metric;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: metric.background,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(metric.icon, color: metric.color, size: 21),
                ),
                const Spacer(),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: metric.background,
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Text(
                      metric.badge,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: metric.color,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              metric.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AdminColors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              metric.value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: AdminColors.text,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveFeedBadge extends StatelessWidget {
  const _LiveFeedBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AdminColors.greenSoft,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: const Color(0xFFD4E5D6)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 8, color: AdminColors.green),
          SizedBox(width: 7),
          Flexible(
            child: Text(
              'Live Order Feed Aktif • Auto-Refresh 15s',
              style: TextStyle(
                color: AdminColors.green,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderTypeBadge extends StatelessWidget {
  const _OrderTypeBadge({required this.type});

  final OnlineOrderType type;

  @override
  Widget build(BuildContext context) {
    final isDelivery = type == OnlineOrderType.delivery;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: isDelivery ? AdminColors.greenSoft : AdminColors.soft,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        type.label,
        style: TextStyle(
          color: isDelivery ? AdminColors.green : AdminColors.muted,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _OrderStatusBadge extends StatelessWidget {
  const _OrderStatusBadge({required this.order});

  final OnlineOrder order;

  @override
  Widget build(BuildContext context) {
    final (foreground, background) = switch (order.status) {
      OnlineOrderStatus.menungguKonfirmasi => (
        AdminColors.red,
        AdminColors.redSoft,
      ),
      OnlineOrderStatus.diproses => (
        AdminColors.primary,
        const Color(0xFFF5DBCD),
      ),
      OnlineOrderStatus.diantar => (
        const Color(0xFF315D85),
        const Color(0xFFE7F0F8),
      ),
      OnlineOrderStatus.selesai => (AdminColors.green, AdminColors.greenSoft),
      OnlineOrderStatus.ditolak => (AdminColors.red, AdminColors.redSoft),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        order.currentStatusLabel,
        style: TextStyle(
          color: foreground,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _EmptyOrders extends StatelessWidget {
  const _EmptyOrders();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Center(
        child: Column(
          children: [
            const Icon(
              Icons.inbox_outlined,
              size: 36,
              color: AdminColors.muted,
            ),
            const SizedBox(height: 8),
            const Text(
              'Tidak ada pesanan yang cocok.',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Ubah kata kunci atau filter untuk melihat pesanan lain.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: AdminColors.muted),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadingOrders extends StatelessWidget {
  const _LoadingOrders();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 40),
      child: Center(child: CircularProgressIndicator()),
    );
  }
}

class _OrdersLoadError extends StatelessWidget {
  const _OrdersLoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              size: 36,
              color: AdminColors.red,
            ),
            const SizedBox(height: 8),
            const Text(
              'Pesanan gagal dimuat.',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              message,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: AdminColors.muted),
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Coba lagi'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OjekSelectionSection extends StatefulWidget {
  const _OjekSelectionSection({
    required this.drivers,
    required this.order,
    required this.onOrderChanged,
    required this.onDriversChanged,
    required this.refreshDrivers,
    required this.startDriverAssignment,
    required this.respondDriverAssignment,
    required this.cancelDriverAssignment,
  });

  final List<OjekDriverSetting> drivers;
  final OnlineOrder order;
  final ValueChanged<OnlineOrder> onOrderChanged;
  final ValueChanged<List<OjekDriverSetting>> onDriversChanged;
  final Future<List<OjekDriverSetting>> Function()? refreshDrivers;
  final Future<Map<String, dynamic>> Function(
    OnlineOrder order,
    String driverId,
    String idempotencyKey,
  )
  startDriverAssignment;
  final Future<Map<String, dynamic>> Function(
    OnlineOrder order,
    String driverId,
    String response,
    String idempotencyKey,
  )
  respondDriverAssignment;
  final Future<Map<String, dynamic>> Function(
    OnlineOrder order,
    String? assignmentId,
    String idempotencyKey,
  )
  cancelDriverAssignment;

  @override
  State<_OjekSelectionSection> createState() => _OjekSelectionSectionState();
}

class _OjekSelectionSectionState extends State<_OjekSelectionSection> {
  late List<OjekDriverSetting> _drivers;
  String? _selectedDriverId;
  _DriverResponseStatus _responseStatus = _DriverResponseStatus.waiting;
  bool _isResponding = false;
  bool _isStarting = false;
  bool _isCancelling = false;
  bool _assignmentStarted = false;
  String? _assignmentId;
  String? _cancelIdempotencyKey;
  final Map<String, String> _startIdempotencyKeys = {};
  final Map<String, String> _responseIdempotencyKeys = {};

  @override
  void initState() {
    super.initState();
    _drivers = widget.drivers;
    _assignmentId = widget.order.assignedAssignmentId;
    _assignmentStarted = _assignmentId != null;
    if (widget.order.assignedAssignmentStatus == 'ACCEPTED') {
      _responseStatus = _DriverResponseStatus.accepted;
    } else if (widget.order.assignedAssignmentStatus == 'REJECTED') {
      _responseStatus = _DriverResponseStatus.rejected;
    } else if (widget.order.assignedAssignmentStatus == 'CANCELLED') {
      _responseStatus = _DriverResponseStatus.cancelled;
    }
    final assignedId = widget.order.assignedDriverId;
    if (assignedId != null &&
        _drivers.any((driver) => driver.id == assignedId)) {
      _selectedDriverId = assignedId;
    }
  }

  @override
  void didUpdateWidget(covariant _OjekSelectionSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.drivers, widget.drivers)) {
      _drivers = widget.drivers;
    }
    if (oldWidget.order.assignedDriverId != widget.order.assignedDriverId ||
        oldWidget.order.assignedAssignmentId !=
            widget.order.assignedAssignmentId ||
        oldWidget.order.assignedAssignmentStatus !=
            widget.order.assignedAssignmentStatus) {
      _assignmentId = widget.order.assignedAssignmentId;
      _assignmentStarted = _assignmentId != null;
      _selectedDriverId = widget.order.assignedDriverId;
      _responseStatus = switch (widget.order.assignedAssignmentStatus) {
        'ACCEPTED' => _DriverResponseStatus.accepted,
        'REJECTED' => _DriverResponseStatus.rejected,
        'CANCELLED' => _DriverResponseStatus.cancelled,
        _ => _DriverResponseStatus.waiting,
      };
    }
  }

  List<OjekDriverSetting> get _availableDrivers => _drivers
      .where(
        (driver) =>
            driver.isOnline &&
            (!driver.isBusy ||
                (_assignmentStarted && driver.id == _selectedDriverId)),
      )
      .toList(growable: false);

  OjekDriverSetting? get _selectedDriver {
    final id = _selectedDriverId;
    if (id == null) return null;
    for (final driver in _drivers) {
      if (driver.id == id &&
          driver.isOnline &&
          (!driver.isBusy ||
              (_assignmentStarted && driver.id == _selectedDriverId))) {
        return driver;
      }
    }
    return null;
  }

  Future<void> _startAssignment(OjekDriverSetting driver) async {
    if (_isStarting) return;
    setState(() {
      _isStarting = true;
      _selectedDriverId = driver.id;
    });

    try {
      final idempotencyKey = _startIdempotencyKeys.putIfAbsent(
        driver.id,
        () => newSupabaseIdempotencyKey('start'),
      );
      final result = await widget.startDriverAssignment(
        widget.order,
        driver.id,
        idempotencyKey,
      );
      final assignmentId = result['assignment_id'];
      if (assignmentId is! String || assignmentId.isEmpty) {
        throw StateError('RPC tidak mengembalikan ID assignment.');
      }
      final assignmentStatus = result['status'] as String? ?? 'PENDING';
      if (!{
        'PENDING',
        'ACCEPTED',
        'REJECTED',
        'CANCELLED',
      }.contains(assignmentStatus)) {
        throw StateError(
          'RPC mengembalikan status assignment yang tidak valid.',
        );
      }
      final isActive =
          assignmentStatus == 'PENDING' || assignmentStatus == 'ACCEPTED';
      if (!mounted) return;
      setState(() {
        _isStarting = false;
        _assignmentStarted = isActive;
        _assignmentId = isActive ? assignmentId : null;
        _responseStatus = switch (assignmentStatus) {
          'ACCEPTED' => _DriverResponseStatus.accepted,
          'REJECTED' => _DriverResponseStatus.rejected,
          'CANCELLED' => _DriverResponseStatus.cancelled,
          _ => _DriverResponseStatus.waiting,
        };
        if (!isActive) _selectedDriverId = null;
      });
      _startIdempotencyKeys.remove(driver.id);
      widget.onOrderChanged(
        widget.order.copyWith(
          assignedDriverId: isActive ? driver.id : null,
          assignedAssignmentId: isActive ? assignmentId : null,
          assignedAssignmentStatus: assignmentStatus,
          clearAssignedDriver: !isActive,
          clearAssignment: !isActive,
        ),
      );
      await _refreshDriverAvailability();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isStarting = false;
        _selectedDriverId = null;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Penugasan gagal: $error')));
    }
  }

  Future<void> _recordResponse(_DriverResponseStatus response) async {
    final driver = _selectedDriver;
    final assignmentId = _assignmentId;
    if (driver == null ||
        assignmentId == null ||
        !_assignmentStarted ||
        _isResponding) {
      return;
    }
    setState(() => _isResponding = true);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          response == _DriverResponseStatus.accepted
              ? 'Konfirmasi respons TERIMA?'
              : 'Konfirmasi respons TOLAK?',
        ),
        content: Text(
          response == _DriverResponseStatus.accepted
              ? 'Catat bahwa ${driver.name} menerima pesanan ini?'
              : 'Catat bahwa ${driver.name} menolak pesanan ini?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            key: const Key('confirm-driver-response'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              response == _DriverResponseStatus.accepted ? 'TERIMA' : 'TOLAK',
            ),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (confirmed != true) {
      setState(() => _isResponding = false);
      return;
    }

    try {
      final responseValue = response == _DriverResponseStatus.accepted
          ? 'ACCEPTED'
          : 'REJECTED';
      final keyName = '$assignmentId:$responseValue';
      final idempotencyKey = _responseIdempotencyKeys.putIfAbsent(
        keyName,
        () => newSupabaseIdempotencyKey('respond'),
      );
      final result = await widget.respondDriverAssignment(
        widget.order,
        driver.id,
        responseValue,
        idempotencyKey,
      );
      final persistedStatus = result['status'] as String?;
      if (!{'ACCEPTED', 'REJECTED', 'CANCELLED'}.contains(persistedStatus)) {
        throw StateError('RPC mengembalikan status respons yang tidak valid.');
      }
      _responseIdempotencyKeys.remove(keyName);
      if (!mounted) return;
      setState(() {
        _isResponding = false;
        _responseStatus = switch (persistedStatus) {
          'ACCEPTED' => _DriverResponseStatus.accepted,
          'REJECTED' => _DriverResponseStatus.rejected,
          _ => _DriverResponseStatus.cancelled,
        };
        if (persistedStatus != 'ACCEPTED') {
          _assignmentStarted = false;
          _assignmentId = null;
          _selectedDriverId = null;
        }
      });
      if (persistedStatus == 'ACCEPTED') {
        widget.onOrderChanged(
          widget.order.copyWith(
            assignedDriverId: driver.id,
            assignedAssignmentStatus: 'ACCEPTED',
          ),
        );
      } else if (persistedStatus == 'REJECTED') {
        widget.onOrderChanged(
          widget.order.copyWith(
            clearAssignedDriver: true,
            clearAssignment: true,
            assignedAssignmentStatus: 'REJECTED',
          ),
        );
      } else {
        widget.onOrderChanged(
          widget.order.copyWith(
            clearAssignedDriver: true,
            clearAssignment: true,
            assignedAssignmentStatus: 'CANCELLED',
          ),
        );
      }
      await _refreshDriverAvailability();
    } catch (error) {
      if (!mounted) return;
      setState(() => _isResponding = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Respons gagal disimpan: $error')));
    }
  }

  Future<void> _cancelAssignment() async {
    if (_isCancelling || !_assignmentStarted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Batalkan assignment?'),
        content: const Text(
          'Assignment aktif akan dibatalkan dan driver dilepaskan jika sudah menerima.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Kembali'),
          ),
          FilledButton(
            key: const Key('confirm-cancel-driver-assignment'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Batalkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isCancelling = true);
    try {
      final idempotencyKey = _cancelIdempotencyKey ??=
          newSupabaseIdempotencyKey('cancel');
      final result = await widget.cancelDriverAssignment(
        widget.order,
        _assignmentId,
        idempotencyKey,
      );
      if (result['status'] != 'CANCELLED') {
        throw StateError('RPC tidak mengonfirmasi status CANCELLED.');
      }
      _cancelIdempotencyKey = null;
      if (!mounted) return;
      setState(() {
        _isCancelling = false;
        _assignmentStarted = false;
        _assignmentId = null;
        _selectedDriverId = null;
        _responseStatus = _DriverResponseStatus.cancelled;
      });
      widget.onOrderChanged(
        widget.order.copyWith(
          clearAssignedDriver: true,
          clearAssignment: true,
          assignedAssignmentStatus: 'CANCELLED',
        ),
      );
      await _refreshDriverAvailability();
    } catch (error) {
      if (!mounted) return;
      setState(() => _isCancelling = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Pembatalan gagal: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final availableDrivers = _availableDrivers;
    final assignedId = widget.order.assignedDriverId;
    final assignedDriver = assignedId == null
        ? null
        : _drivers.where((driver) => driver.id == assignedId).firstOrNull;
    final selectedDriver = _selectedDriver;

    return _DetailSection(
      title: 'Pemilihan Ojek',
      children: [
        const Text(
          'Pilih ojek tersedia secara manual untuk pesanan DELIVERY.',
          style: TextStyle(color: AdminColors.muted, fontSize: 12),
        ),
        const SizedBox(height: 10),
        if (availableDrivers.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Tidak ada ojek online yang tersedia saat ini.',
              style: TextStyle(
                color: AdminColors.red,
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        else
          DropdownButtonFormField<String>(
            key: const Key('order-driver-select'),
            initialValue: _selectedDriverId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Ojek tersedia',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final driver in availableDrivers)
                DropdownMenuItem(
                  value: driver.id,
                  child: Text(
                    '${driver.name} • ${driver.whatsappNumber}'
                    '${driver.vehiclePlate == null ? '' : ' • ${driver.vehiclePlate}'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: _responseStatus == _DriverResponseStatus.accepted
                ? null
                : _isStarting || _assignmentStarted
                ? null
                : (value) {
                    if (value == null) return;
                    final driver = availableDrivers
                        .where((item) => item.id == value)
                        .firstOrNull;
                    if (driver != null) {
                      unawaited(_startAssignment(driver));
                    }
                  },
          ),
        if (assignedId != null && assignedDriver == null)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Ojek yang ditugaskan pada pesanan tidak ditemukan.',
              style: TextStyle(color: AdminColors.red, fontSize: 12),
            ),
          )
        else if (assignedId != null && assignedDriver != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              assignedDriver.isOnline && !assignedDriver.isBusy
                  ? 'Ojek saat ini: ${assignedDriver.name}'
                  : 'Ojek saat ini tidak tersedia untuk pemilihan baru.',
              style: const TextStyle(color: AdminColors.muted, fontSize: 12),
            ),
          ),
        if (availableDrivers.isNotEmpty) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('order-open-driver-whatsapp'),
            onPressed:
                _assignmentStarted &&
                    !_isStarting &&
                    selectedDriver != null &&
                    validateWhatsappNumber(selectedDriver.whatsappNumber) ==
                        null
                ? () => _openDriverWhatsapp(selectedDriver)
                : null,
            icon: const Icon(Icons.chat_outlined),
            label: const Text('Buka WhatsApp untuk mengirim'),
          ),
          if (selectedDriver != null &&
              validateWhatsappNumber(selectedDriver.whatsappNumber) != null)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Nomor WhatsApp ojek tidak valid.',
                style: TextStyle(color: AdminColors.red, fontSize: 12),
              ),
            ),
          if (_assignmentStarted &&
              !_isStarting &&
              selectedDriver != null &&
              _responseStatus == _DriverResponseStatus.waiting) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  key: const Key('order-driver-accept'),
                  onPressed: _isResponding
                      ? null
                      : () => _recordResponse(_DriverResponseStatus.accepted),
                  child: const Text('TERIMA'),
                ),
                OutlinedButton(
                  key: const Key('order-driver-reject'),
                  onPressed: _isResponding
                      ? null
                      : () => _recordResponse(_DriverResponseStatus.rejected),
                  child: const Text('TOLAK'),
                ),
              ],
            ),
          ],
        ],
        if (_isStarting)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Menyimpan penugasan di Supabase…',
              style: TextStyle(
                color: AdminColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        else if (_assignmentStarted &&
            _responseStatus == _DriverResponseStatus.waiting &&
            selectedDriver != null)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Status: Menunggu Respons',
              style: TextStyle(
                color: AdminColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        else if (_responseStatus == _DriverResponseStatus.accepted)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Status: TERIMA tersimpan di Supabase.',
              style: TextStyle(
                color: AdminColors.green,
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        else if (_responseStatus == _DriverResponseStatus.rejected)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Status: TOLAK tersimpan — pilih ojek pengganti.',
              style: TextStyle(
                color: AdminColors.red,
                fontWeight: FontWeight.w700,
              ),
            ),
          )
        else if (_responseStatus == _DriverResponseStatus.cancelled)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Status: Assignment dibatalkan di Supabase.',
              style: TextStyle(
                color: AdminColors.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        if (_assignmentStarted && _assignmentId != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: OutlinedButton(
              key: const Key('order-driver-cancel'),
              onPressed: _isCancelling ? null : _cancelAssignment,
              child: const Text('BATALKAN ASSIGNMENT'),
            ),
          ),
        if (selectedDriver != null) ...[
          const SizedBox(height: 10),
          _DetailLine(label: 'Nama Ojek', value: selectedDriver.name),
          _DetailLine(
            label: 'Nomor WhatsApp',
            value: selectedDriver.whatsappNumber,
          ),
          _DetailLine(
            label: 'Nomor kendaraan',
            value: selectedDriver.vehiclePlate ?? 'Belum diisi',
          ),
          const SizedBox(height: 6),
          const Text(
            'Penugasan tersimpan di Supabase. Kirim pesan WhatsApp secara manual.',
            style: TextStyle(color: AdminColors.muted, fontSize: 11),
          ),
          if (_googleMapsUri != null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('order-open-maps'),
              onPressed: _openGoogleMaps,
              icon: const Icon(Icons.map_outlined),
              label: const Text('Buka Lokasi Google Maps'),
            ),
          ],
        ],
      ],
    );
  }

  Uri? get _googleMapsUri {
    final latitude = widget.order.deliveryLatitude;
    final longitude = widget.order.deliveryLongitude;
    if (latitude == null || longitude == null) return null;
    try {
      return buildGoogleMapsUri(latitude: latitude, longitude: longitude);
    } on ArgumentError {
      return null;
    }
  }

  Future<void> _refreshDriverAvailability() async {
    final refreshDrivers = widget.refreshDrivers;
    if (refreshDrivers == null) return;
    try {
      final refreshedDrivers = await refreshDrivers();
      if (!mounted) return;
      setState(() => _drivers = refreshedDrivers);
      widget.onDriversChanged(refreshedDrivers);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Perubahan tersimpan, tetapi daftar ojek gagal diperbarui: $error',
          ),
        ),
      );
    }
  }

  Future<void> _openDriverWhatsapp(OjekDriverSetting driver) async {
    try {
      final mapsUri = _googleMapsUri;
      final message = buildDriverAssignmentMessage(
        ticketCode: widget.order.orderNumber,
        customerName: widget.order.customerName,
        customerWhatsapp: widget.order.whatsappNumber,
        address: widget.order.address,
        items: [
          for (final item in widget.order.items)
            DriverAssignmentItem(
              name: item.name,
              quantity: item.quantity,
              toppings: item.toppings,
              note: item.kitchenNote,
            ),
        ],
        totalPayment: widget.order.totalPayment,
        googleMapsUri: mapsUri,
      );
      final opened = await launchUrl(
        buildDriverWhatsappUri(
          whatsappNumber: driver.whatsappNumber,
          message: message,
        ),
        mode: LaunchMode.externalApplication,
      );
      if (!mounted) return;
      if (!opened) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('WhatsApp tidak dapat dibuka.')),
        );
      }
    } on ArgumentError catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message.toString())));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('WhatsApp tidak dapat dibuka.')),
      );
    }
  }

  Future<void> _openGoogleMaps() async {
    final uri = _googleMapsUri;
    if (uri == null) return;
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!mounted) return;
      if (!opened) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Google Maps tidak dapat dibuka.')),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Google Maps tidak dapat dibuka.')),
      );
    }
  }
}

class _OrderDetailDrawer extends StatefulWidget {
  const _OrderDetailDrawer({
    required this.order,
    required this.drivers,
    required this.onOrderChanged,
    required this.refreshDrivers,
    required this.startDriverAssignment,
    required this.respondDriverAssignment,
    required this.cancelDriverAssignment,
    required this.transitionOrderStatus,
  });

  final OnlineOrder order;
  final List<OjekDriverSetting> drivers;
  final ValueChanged<OnlineOrder> onOrderChanged;
  final Future<List<OjekDriverSetting>> Function()? refreshDrivers;
  final Future<Map<String, dynamic>> Function(
    OnlineOrder order,
    String driverId,
    String idempotencyKey,
  )
  startDriverAssignment;
  final Future<Map<String, dynamic>> Function(
    OnlineOrder order,
    String driverId,
    String response,
    String idempotencyKey,
  )
  respondDriverAssignment;
  final Future<Map<String, dynamic>> Function(
    OnlineOrder order,
    String? assignmentId,
    String idempotencyKey,
  )
  cancelDriverAssignment;
  final Future<Map<String, dynamic>> Function(
    OnlineOrder order,
    String status,
    String? rejectionReason,
    String idempotencyKey,
  )
  transitionOrderStatus;

  @override
  State<_OrderDetailDrawer> createState() => _OrderDetailDrawerState();
}

class _OrderDetailDrawerState extends State<_OrderDetailDrawer> {
  final GlobalKey<ScaffoldMessengerState> _drawerMessengerKey =
      GlobalKey<ScaffoldMessengerState>();
  final Map<String, String> _transitionIdempotencyKeys = {};
  late OnlineOrder _order;
  late List<OjekDriverSetting> _drivers;
  bool _isTransitioning = false;

  @override
  void initState() {
    super.initState();
    _order = widget.order;
    _drivers = widget.drivers;
  }

  @override
  void didUpdateWidget(covariant _OrderDetailDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.drivers, widget.drivers)) {
      _drivers = widget.drivers;
    }
  }

  Future<void> _refreshDrawerDrivers() async {
    final refreshDrivers = widget.refreshDrivers;
    if (refreshDrivers == null) return;
    try {
      final refreshedDrivers = await refreshDrivers();
      if (mounted) setState(() => _drivers = refreshedDrivers);
    } catch (error) {
      if (!mounted) return;
      _drawerMessengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text(
            'Perubahan tersimpan, tetapi daftar ojek gagal diperbarui: $error',
          ),
        ),
      );
    }
  }

  Future<void> _performTransition(OnlineOrderStatus nextStatus) async {
    String? rejectionReason;
    if (nextStatus == OnlineOrderStatus.diproses) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Terima pesanan?'),
          content: Text(
            'Pesanan ${_order.orderNumber} akan diteruskan ke dapur. '
            'Waktu konfirmasi dan mulai proses akan dicatat.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Kembali'),
            ),
            FilledButton(
              key: const Key('confirm-order-transition'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Ya, Terima & Proses'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    } else if (nextStatus == OnlineOrderStatus.ditolak) {
      rejectionReason = await showDialog<String>(
        context: context,
        builder: (_) => const _RejectOrderDialog(),
      );
      if (rejectionReason == null || !mounted) return;
    }

    if (_isTransitioning) return;
    final dbStatus = switch (nextStatus) {
      OnlineOrderStatus.menungguKonfirmasi => 'MENUNGGU_KONFIRMASI',
      OnlineOrderStatus.diproses => 'DIPROSES',
      OnlineOrderStatus.diantar => 'DIANTAR',
      OnlineOrderStatus.selesai => 'SELESAI',
      OnlineOrderStatus.ditolak => 'DITOLAK',
    };
    final keyName = '$dbStatus:${rejectionReason ?? ''}';
    final idempotencyKey = _transitionIdempotencyKeys.putIfAbsent(
      keyName,
      () => newSupabaseIdempotencyKey('transition'),
    );
    setState(() => _isTransitioning = true);
    try {
      final result = await widget.transitionOrderStatus(
        _order,
        dbStatus,
        rejectionReason,
        idempotencyKey,
      );
      final persistedStatus = result['order_status'];
      if (persistedStatus != dbStatus) {
        if (!mounted) return;
        setState(() => _isTransitioning = false);
        _drawerMessengerKey.currentState?.showSnackBar(
          SnackBar(
            content: Text(
              'Status aktual pesanan di Supabase adalah '
              '${persistedStatus ?? 'tidak diketahui'}. Tutup dan buka kembali '
              'detail untuk memuat keadaan terbaru.',
            ),
          ),
        );
        return;
      }
      _transitionIdempotencyKeys.remove(keyName);
      final refreshedOrder = result['_updated_order'];
      final updatedOrder = refreshedOrder is OnlineOrder
          ? refreshedOrder
          : _order.transitionTo(nextStatus, rejectionReason: rejectionReason);
      widget.onOrderChanged(updatedOrder);
      if (!mounted) return;
      setState(() {
        _order = updatedOrder;
        _isTransitioning = false;
      });
      if (nextStatus == OnlineOrderStatus.selesai ||
          nextStatus == OnlineOrderStatus.ditolak) {
        await _refreshDrawerDrivers();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _isTransitioning = false);
      _drawerMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('Perubahan status gagal disimpan: $error')),
      );
    }
  }

  Future<void> _openWhatsApp() async {
    final internationalNumber = normalizeWhatsappNumber(_order.whatsappNumber);
    if (validateWhatsappNumber(internationalNumber) != null) {
      _drawerMessengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('Nomor WhatsApp pelanggan tidak valid.')),
      );
      return;
    }
    final message = buildCustomerOrderMessage(
      ticketCode: _order.orderNumber,
      customerName: _order.customerName,
      status: _order.currentStatusLabel,
      address: _order.address,
      items: [
        for (final item in _order.items)
          DriverAssignmentItem(
            name: item.name,
            quantity: item.quantity,
            toppings: item.toppings,
            note: item.kitchenNote,
          ),
      ],
    );
    final launched = await launchUrl(
      Uri.https('wa.me', '/$internationalNumber', {'text': message}),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && mounted) {
      _drawerMessengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('WhatsApp tidak dapat dibuka.')),
      );
    }
  }

  void _printKitchenSlip() {
    _drawerMessengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text('Struk dapur ${_order.orderNumber} siap dicetak.'),
      ),
    );
  }

  String? get _primaryActionLabel => switch (_order.status) {
    OnlineOrderStatus.menungguKonfirmasi =>
      'Terima & Proses Pesanan (Kirim ke Dapur)',
    OnlineOrderStatus.diproses => 'Kirim Pesanan / Panggil Kurir',
    OnlineOrderStatus.diantar => 'Selesaikan Pesanan',
    OnlineOrderStatus.selesai || OnlineOrderStatus.ditolak => null,
  };

  OnlineOrderStatus? get _primaryActionStatus => switch (_order.status) {
    OnlineOrderStatus.menungguKonfirmasi => OnlineOrderStatus.diproses,
    OnlineOrderStatus.diproses => OnlineOrderStatus.diantar,
    OnlineOrderStatus.diantar => OnlineOrderStatus.selesai,
    OnlineOrderStatus.selesai || OnlineOrderStatus.ditolak => null,
  };

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth < 560 ? constraints.maxWidth : 560.0;
        return Material(
          color: AdminColors.surface,
          elevation: 18,
          child: SizedBox(
            width: width,
            height: constraints.maxHeight,
            child: ScaffoldMessenger(
              key: _drawerMessengerKey,
              child: Scaffold(
                backgroundColor: AdminColors.surface,
                body: SafeArea(
                  child: Column(
                    children: [
                      _buildHeader(context),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _OrderProgressStepper(order: _order),
                              if (_order.status ==
                                  OnlineOrderStatus.ditolak) ...[
                                const SizedBox(height: 14),
                                _RejectionNotice(
                                  reason: _order.rejectionReason ?? '-',
                                  timestamp: _order.timestamps.rejectedAt,
                                ),
                              ],
                              const SizedBox(height: 16),
                              _buildCustomerSection(),
                              const SizedBox(height: 14),
                              if (_order.type == OnlineOrderType.delivery) ...[
                                _OjekSelectionSection(
                                  drivers: _drivers,
                                  order: _order,
                                  onDriversChanged: (drivers) {
                                    setState(() => _drivers = drivers);
                                  },
                                  refreshDrivers: widget.refreshDrivers,
                                  startDriverAssignment:
                                      widget.startDriverAssignment,
                                  respondDriverAssignment:
                                      widget.respondDriverAssignment,
                                  cancelDriverAssignment:
                                      widget.cancelDriverAssignment,
                                  onOrderChanged: (updatedOrder) {
                                    setState(() => _order = updatedOrder);
                                    widget.onOrderChanged(updatedOrder);
                                  },
                                ),
                                const SizedBox(height: 14),
                              ],
                              _buildItemsSection(),
                              const SizedBox(height: 14),
                              _buildPaymentSection(),
                            ],
                          ),
                        ),
                      ),
                      _buildFooter(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AdminColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pesanan ${_order.orderNumber}',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: AdminColors.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const AdminStatusPill(label: 'Online Order'),
                    _OrderStatusBadge(order: _order),
                    Text(
                      'Masuk ${formatWibTime(_order.timestamps.createdAt)}',
                      style: const TextStyle(
                        color: AdminColors.muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('order-drawer-close'),
            tooltip: 'Tutup',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomerSection() {
    return _DetailSection(
      title: 'Informasi Pelanggan & Pengantaran',
      children: [
        _DetailLine(label: 'Nama Pelanggan', value: _order.customerName),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Nomor WhatsApp',
                  style: TextStyle(color: AdminColors.muted, fontSize: 12),
                ),
              ),
              Text(
                _order.whatsappNumber,
                style: const TextStyle(
                  color: AdminColors.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                key: const Key('order-open-whatsapp'),
                tooltip: 'Hubungi via WhatsApp',
                visualDensity: VisualDensity.compact,
                onPressed: _openWhatsApp,
                icon: const Icon(
                  Icons.chat_outlined,
                  size: 19,
                  color: AdminColors.green,
                ),
              ),
            ],
          ),
        ),
        _DetailLine(
          label: _order.type == OnlineOrderType.delivery
              ? 'Alamat Pengantaran'
              : 'Jenis Penjemputan',
          value: _order.address ?? 'Pickup di gerai',
        ),
        if (_order.type == OnlineOrderType.delivery) ...[
          _DetailLine(
            label: 'Jarak',
            value: '${_order.distanceKm?.toStringAsFixed(1) ?? '-'} km',
          ),
          _DetailLine(
            label: 'Estimasi Pengantaran',
            value: '${_order.estimatedDeliveryMinutes ?? '-'} menit',
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AdminColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AdminColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Catatan Driver',
                  style: TextStyle(
                    color: AdminColors.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(_order.driverNote ?? 'Tidak ada catatan driver.'),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildItemsSection() {
    return _DetailSection(
      title: 'Rincian Menu',
      children: [
        for (final item in _order.items) ...[
          _OrderItemDetail(item: item),
          const Divider(height: 16, color: AdminColors.border),
        ],
      ],
    );
  }

  Widget _buildPaymentSection() {
    return _DetailSection(
      title: 'Rincian Pembayaran',
      children: [
        _DetailLine(label: 'Metode & Status Bayar', value: _order.paymentLabel),
        _DetailLine(
          label: 'Subtotal Menu',
          value: _formatRupiah(_order.subtotalMenu),
        ),
        _DetailLine(
          label: 'Ongkos Kirim',
          value: _formatRupiah(_order.deliveryFee),
        ),
        _DetailLine(label: 'PB1 (10%)', value: _formatRupiah(_order.pb1)),
        _DetailLine(
          label: 'Total Pembayaran',
          value: _formatRupiah(_order.totalPayment),
          isEmphasized: true,
        ),
      ],
    );
  }

  Widget _buildFooter() {
    final actionLabel = _primaryActionLabel;
    final actionStatus = _primaryActionStatus;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      decoration: const BoxDecoration(
        color: AdminColors.surface,
        border: Border(top: BorderSide(color: AdminColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('order-print-kitchen'),
                onPressed: _printKitchenSlip,
                icon: const Icon(Icons.print_outlined, size: 18),
                label: const Text('Cetak Struk Dapur'),
              ),
              if (_order.status == OnlineOrderStatus.menungguKonfirmasi)
                TextButton.icon(
                  key: const Key('order-action-reject'),
                  onPressed: _isTransitioning
                      ? null
                      : () => _performTransition(OnlineOrderStatus.ditolak),
                  icon: const Icon(Icons.close, color: AdminColors.red),
                  label: const Text(
                    'Tolak Pesanan',
                    style: TextStyle(color: AdminColors.red),
                  ),
                ),
            ],
          ),
          if (actionLabel != null && actionStatus != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: Key('order-action-${actionStatus.name}'),
                onPressed: _isTransitioning
                    ? null
                    : () => _performTransition(actionStatus),
                icon: Icon(switch (actionStatus) {
                  OnlineOrderStatus.diproses => Icons.soup_kitchen_outlined,
                  OnlineOrderStatus.diantar => Icons.delivery_dining_outlined,
                  _ => Icons.task_alt,
                }),
                label: Text(_isTransitioning ? 'Menyimpan...' : actionLabel),
                style: FilledButton.styleFrom(
                  backgroundColor: actionStatus == OnlineOrderStatus.selesai
                      ? AdminColors.green
                      : AdminColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RejectOrderDialog extends StatefulWidget {
  const _RejectOrderDialog();

  @override
  State<_RejectOrderDialog> createState() => _RejectOrderDialogState();
}

class _RejectOrderDialogState extends State<_RejectOrderDialog> {
  final TextEditingController _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tolak pesanan?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Masukkan alasan penolakan. Alasan ini dicatat pada order.',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('rejection-reason-input'),
            controller: _reasonController,
            autofocus: true,
            maxLines: 3,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Contoh: stok menu habis',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Kembali'),
        ),
        FilledButton(
          key: const Key('confirm-order-rejection'),
          onPressed: _reasonController.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(_reasonController.text.trim()),
          child: const Text('Konfirmasi Penolakan'),
        ),
      ],
    );
  }
}

class _DetailSection extends StatelessWidget {
  const _DetailSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AdminColors.soft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({
    required this.label,
    required this.value,
    this.isEmphasized = false,
  });

  final String label;
  final String value;
  final bool isEmphasized;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: AdminColors.muted, fontSize: 12),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isEmphasized ? FontWeight.w800 : FontWeight.w600,
                color: isEmphasized ? AdminColors.primary : AdminColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderItemDetail extends StatelessWidget {
  const _OrderItemDetail({required this.item});

  final OnlineOrderItem item;

  @override
  Widget build(BuildContext context) {
    final options = [...item.variations, ...item.toppings].join(' • ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${item.quantity}x ${item.name}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Text(_formatRupiah(item.totalPrice)),
            ],
          ),
          if (options.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                options,
                style: const TextStyle(color: AdminColors.muted, fontSize: 11),
              ),
            ),
          if (item.kitchenNote != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                'Catatan dapur: ${item.kitchenNote}',
                style: const TextStyle(
                  color: AdminColors.primary,
                  fontSize: 11,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _OrderProgressStepper extends StatelessWidget {
  const _OrderProgressStepper({required this.order});

  final OnlineOrder order;

  @override
  Widget build(BuildContext context) {
    final activeStep = switch (order.status) {
      OnlineOrderStatus.menungguKonfirmasi || OnlineOrderStatus.ditolak => 0,
      OnlineOrderStatus.diproses => 1,
      OnlineOrderStatus.diantar => 2,
      OnlineOrderStatus.selesai => 3,
    };
    final labels = [
      'Menunggu',
      'Dapur (Diproses)',
      order.type == OnlineOrderType.pickup
          ? 'Diantar (Siap Diambil)'
          : 'Diantar (Kurir)',
      'Selesai',
    ];
    final timestamps = [
      order.timestamps.createdAt,
      order.timestamps.processedAt,
      order.timestamps.deliveredAt,
      order.timestamps.completedAt,
    ];

    return _DetailSection(
      title: 'Alur Pesanan',
      children: [
        for (var index = 0; index < labels.length; index++)
          _OrderProgressStep(
            index: index,
            label: labels[index],
            timestamp: timestamps[index],
            activeStep: activeStep,
            isRejected: order.status == OnlineOrderStatus.ditolak,
            isLast: index == labels.length - 1,
          ),
      ],
    );
  }
}

class _OrderProgressStep extends StatelessWidget {
  const _OrderProgressStep({
    required this.index,
    required this.label,
    required this.timestamp,
    required this.activeStep,
    required this.isRejected,
    required this.isLast,
  });

  final int index;
  final String label;
  final DateTime? timestamp;
  final int activeStep;
  final bool isRejected;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final isComplete = index < activeStep || activeStep == 3;
    final isActive = index == activeStep && activeStep != 3;
    final color = isComplete
        ? AdminColors.green
        : isActive
        ? AdminColors.primary
        : AdminColors.muted;
    final pendingLabel = isRejected
        ? 'Tidak dilanjutkan'
        : index == activeStep + 1
        ? 'Estimasi menyusul'
        : 'Menunggu tahap sebelumnya';

    return Row(
      key: Key('order-step-$index'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 30,
          child: Column(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isComplete || isActive ? color : AdminColors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isComplete || isActive ? color : AdminColors.border,
                    width: 1.5,
                  ),
                ),
                child: isComplete
                    ? const Icon(Icons.check, color: Colors.white, size: 15)
                    : Text(
                        '${index + 1}',
                        style: TextStyle(
                          color: isActive ? Colors.white : AdminColors.muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
              if (!isLast)
                Container(
                  width: 2,
                  height: 32,
                  margin: const EdgeInsets.symmetric(vertical: 3),
                  color: index < activeStep
                      ? AdminColors.green
                      : AdminColors.border,
                ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: isComplete || isActive
                        ? AdminColors.text
                        : AdminColors.muted,
                    fontSize: 12,
                    fontWeight: isComplete || isActive
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  key: Key('order-step-time-$index'),
                  timestamp == null
                      ? pendingLabel
                      : _formatStepTime(timestamp!),
                  style: TextStyle(
                    color: timestamp == null ? AdminColors.muted : color,
                    fontSize: 11,
                    fontWeight: timestamp == null
                        ? FontWeight.normal
                        : FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RejectionNotice extends StatelessWidget {
  const _RejectionNotice({required this.reason, required this.timestamp});

  final String reason;
  final DateTime? timestamp;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AdminColors.redSoft,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pesanan Ditolak',
            style: TextStyle(
              color: AdminColors.red,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(reason, style: const TextStyle(fontSize: 12)),
          if (timestamp != null) ...[
            const SizedBox(height: 4),
            Text(
              'Ditolak ${_formatStepTime(timestamp!)}',
              style: const TextStyle(color: AdminColors.red, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }
}
