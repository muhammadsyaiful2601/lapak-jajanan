import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:lapak_jajanan/data/models/ojek_driver_model.dart';
import 'package:lapak_jajanan/features/admin/data/online_order_repository.dart';
import 'package:lapak_jajanan/features/admin/models/online_order_model.dart';
import 'package:lapak_jajanan/features/shared/widgets/admin_widgets.dart';
import 'package:lapak_jajanan/features/shared/widgets/mobile_motion.dart';
import 'package:lapak_jajanan/utils/error_message_helper.dart';
import 'package:lapak_jajanan/utils/whatsapp_dispatch_helper.dart';

final _rupiahFormatter = NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp',
  decimalDigits: 0,
);

String _formatRupiah(int amount) => _rupiahFormatter.format(amount);
String _formatStepTime(DateTime timestamp) =>
    formatWibTime(timestamp).replaceFirst(' WIB', '');

enum _OrderTypeFilter { all, delivery, pickup }

enum _PaymentFilter { all, qris, cash }

class OrdersPage extends StatefulWidget {
  const OrdersPage({super.key, @visibleForTesting this.initialOrders});

  @visibleForTesting
  final List<OnlineOrder>? initialOrders;

  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  final TextEditingController _searchController = TextEditingController();
  final OnlineOrderRepository _repository = const OnlineOrderRepository();
  late List<OnlineOrder> _orders;
  late DateTime _lastRefreshedAt;
  Timer? _refreshTimer;
  RealtimeChannel? _orderChannel;
  bool _isLoading = false;
  String? _loadError;
  OnlineOrderStatus? _statusFilter;
  _OrderTypeFilter _typeFilter = _OrderTypeFilter.all;
  _PaymentFilter _paymentFilter = _PaymentFilter.all;
  String _searchQuery = '';
  bool _soundEnabled = true;

  bool get _isLive => _repository.isEnabled;

  @override
  void initState() {
    super.initState();
    _lastRefreshedAt = DateTime.now();
    if (widget.initialOrders case final initialOrders?) {
      _orders = initialOrders;
    } else if (_isLive) {
      _orders = const [];
      unawaited(_loadOrders());
      _subscribeOrders();
    } else {
      _orders = const [];
      _loadError = 'Supabase belum dikonfigurasi.';
    }
    if (_isLive && widget.initialOrders == null) {
      _refreshTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => unawaited(_loadOrders()),
      );
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _searchController.dispose();
    if (_orderChannel != null) {
      unawaited(_repository.client.removeChannel(_orderChannel!));
    }
    super.dispose();
  }

  /// Muat ulang pesanan dari Supabase.
  Future<void> _loadOrders() async {
    if (!_isLive || _isLoading) return;
    setState(() => _isLoading = true);
    try {
      final orders = await _repository.fetchOrders();
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _loadError = null;
        _lastRefreshedAt = DateTime.now();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadError = friendlyErrorMessage(error));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Dengar perubahan pesanan (pesanan baru / status dari perangkat lain).
  void _subscribeOrders() {
    _orderChannel = _repository.client
        .channel('cashier-online-orders')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'orders',
          callback: (_) => unawaited(_loadOrders()),
        )
        .subscribe();
  }

  /// Tulis perubahan status ke Supabase lalu segarkan daftar.
  Future<void> _persistTransition(
    OnlineOrder order,
    OnlineOrderStatus nextStatus,
    String? rejectionReason,
  ) async {
    if (!_isLive || order.id == null) return;
    await _repository.updateStatus(
      order: order,
      status: nextStatus,
      rejectionReason: rejectionReason,
    );
    await _loadOrders();
  }

  Future<void> _persistCashPayment(OnlineOrder order) async {
    if (!_isLive || order.id == null) return;
    await _repository.confirmCashPayment(order: order);
    await _loadOrders();
  }

  Future<void> _persistQrisPayment(OnlineOrder order) async {
    if (!_isLive || order.id == null) return;
    await _repository.confirmQrisPayment(order: order);
    await _loadOrders();
  }

  Future<List<OjekDriverModel>> _fetchAvailableDrivers() =>
      _repository.fetchAvailableDrivers();

  Future<void> _assignDriverAndDispatch(
    OnlineOrder order,
    String driverId,
  ) async {
    if (!_isLive || order.id == null) return;
    await _repository.assignDriverAndDispatch(order: order, driverId: driverId);
    await _loadOrders();
  }

  void _resendDriverWhatsApp(OnlineOrder order) {
    final whatsappNumber = order.driverWhatsApp;
    if (whatsappNumber == null || whatsappNumber.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nomor WhatsApp ojek tidak tersedia.')),
      );
      return;
    }
    final message = WhatsappDispatchHelper.buildDriverMessage(
      orderNumber: order.orderNumber,
      customerName: order.customerName,
      customerWhatsApp: order.whatsappNumber,
      address: order.address,
      itemLines: order.items.map((item) {
        final parts = <String>['${item.quantity}x ${item.name}'];
        if (item.variations.isNotEmpty) {
          parts.add('(${item.variations.join(', ')})');
        }
        if (item.toppings.isNotEmpty) {
          parts.add('[+${item.toppings.join(', ')}]');
        }
        return parts.join(' ');
      }).toList(),
      paymentLabel: _paymentLabel(order),
      amountLabel: _formatRupiah(order.totalPayment),
      mapsLink: WhatsappDispatchHelper.buildMapsLink(
        latitude: order.deliveryLat,
        longitude: order.deliveryLng,
        addressText: order.address,
      ),
    );
    WhatsappDispatchHelper.openDriverChat(
      driverWhatsAppNumber: whatsappNumber,
      message: message,
    ).then((launched) {
      if (!mounted) return;
      if (!launched) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'WhatsApp tidak dapat dibuka. Pesanan tetap ditandai sedang dikirim.',
            ),
          ),
        );
      }
    });
  }

  String _paymentLabel(OnlineOrder order) {
    if (order.paymentMethod == OnlinePaymentMethod.qris) {
      return order.paymentStatus == OnlinePaymentStatus.lunas
          ? 'Lunas (QRIS)'
          : 'Belum Lunas (QRIS)';
    }
    return order.paymentStatus == OnlinePaymentStatus.lunas
        ? 'Lunas (Tunai)'
        : 'COD / Tunai';
  }

  Future<void> _refreshNow() async {
    if (!_isLive) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Mode demo: data pesanan memakai data lokal.'),
        ),
      );
      return;
    }
    await _loadOrders();
    if (_loadError != null || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Daftar pesanan diperbarui.')));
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
          onOrderChanged: _updateOrder,
          onPersistTransition: _persistTransition,
          onPersistCashPayment: _persistCashPayment,
          onPersistQrisPayment: _persistQrisPayment,
          onFetchDrivers: _fetchAvailableDrivers,
          onAssignDriverAndDispatch: _assignDriverAndDispatch,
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

    if (MediaQuery.sizeOf(context).width >= 800) {
      return _buildWideLayout(completedToday.length, completedRevenue);
    }

    final compact = MediaQuery.sizeOf(context).width < 480;
    final horizontalPadding = compact ? 16.0 : 22.0;
    return SafeArea(
      child: ListView(
        key: const Key('orders-scroll-view'),
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          18,
          horizontalPadding,
          32,
        ),
        children: [
          _buildHeader(),
          const SizedBox(height: 18),
          if (_loadError != null) ...[
            _buildErrorBanner(),
            const SizedBox(height: 12),
          ],
          if (_isLoading && _orders.isEmpty) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 12),
          ],
          _buildMetrics(completedToday.length, completedRevenue),
          const SizedBox(height: 14),
          _buildFilters(),
          const SizedBox(height: 14),
          _buildOrdersList(),
        ],
      ),
    );
  }

  Widget _buildWideLayout(int completedCount, int completedRevenue) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final compactHeader = constraints.maxWidth < 900;
                return Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!compactHeader)
                            Text(
                              'OPERASIONAL ONLINE',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: AdminColors.primary,
                                    letterSpacing: 1,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          Text(
                            'Pesanan Pelanggan Online',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                (compactHeader
                                        ? Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                        : Theme.of(context)
                                              .textTheme
                                              .titleLarge)
                                    ?.copyWith(
                                      color: AdminColors.text,
                                      fontWeight: FontWeight.w800,
                                    ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (compactHeader)
                      const Tooltip(
                        message: 'Live Order Feed Aktif • Auto-Refresh 15s',
                        child: Icon(
                          Icons.circle,
                          size: 10,
                          color: AdminColors.green,
                        ),
                      )
                    else
                      const _LiveFeedBadge(),
                    const SizedBox(width: 4),
                    IconButton(
                      key: const Key('order-sound-toggle'),
                      tooltip:
                          'Suara Notifikasi: ${_soundEnabled ? 'Nyala' : 'Mati'}',
                      onPressed: () =>
                          setState(() => _soundEnabled = !_soundEnabled),
                      icon: Icon(
                        _soundEnabled
                            ? Icons.volume_up_outlined
                            : Icons.volume_off,
                      ),
                    ),
                    MobileAsyncActionButton(
                      key: const Key('order-refresh'),
                      tooltip: 'Segarkan Sekarang',
                      label: const SizedBox.shrink(),
                      onAction: _refreshNow,
                      isSuccessful: () => !_isLive || _loadError == null,
                      style: ActionButtonStyle.iconFilled,
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                );
              },
            ),
            if (_loadError != null) ...[
              const SizedBox(height: 6),
              _buildCompactErrorBanner(),
            ],
            if (_isLoading && _orders.isEmpty)
              const LinearProgressIndicator(minHeight: 2),
            const SizedBox(height: 8),
            _buildMetrics(completedCount, completedRevenue, wide: true),
            const SizedBox(height: 8),
            _buildFilters(compact: true),
            const SizedBox(height: 8),
            Expanded(child: _buildOrdersList(expanded: true)),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactErrorBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFF3B5B5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off, color: Color(0xFFB3261E), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Pesanan gagal dimuat: $_loadError',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFF8C1D18), fontSize: 11),
            ),
          ),
          TextButton(
            onPressed: () => unawaited(_loadOrders()),
            child: const Text('Coba lagi'),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF3B5B5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.cloud_off, color: Color(0xFFB3261E), size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pesanan Supabase gagal dimuat',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: const Color(0xFF8C1D18),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _loadError!,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: const Color(0xFF8C1D18)),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => unawaited(_loadOrders()),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Coba lagi'),
                ),
              ],
            ),
          ),
        ],
      ),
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
            LayoutBuilder(
              builder: (context, constraints) {
                final denseActions = constraints.maxWidth < 460;
                final shortLabels = constraints.maxWidth < 330;
                final buttonPadding = EdgeInsets.symmetric(
                  horizontal: denseActions ? 10 : 14,
                  vertical: 10,
                );
                final buttonTextStyle = TextStyle(
                  fontSize: denseActions ? 12 : 13,
                  fontWeight: FontWeight.w700,
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Tooltip(
                            message:
                                'Suara Notifikasi: ${_soundEnabled ? 'Nyala' : 'Mati'}',
                            child: OutlinedButton.icon(
                              key: const Key('order-sound-toggle'),
                              onPressed: () => setState(
                                () => _soundEnabled = !_soundEnabled,
                              ),
                              style: OutlinedButton.styleFrom(
                                padding: buttonPadding,
                                textStyle: buttonTextStyle,
                                visualDensity: VisualDensity.compact,
                              ),
                              icon: Icon(
                                _soundEnabled
                                    ? Icons.volume_up_outlined
                                    : Icons.volume_off,
                                size: 17,
                              ),
                              label: Text(
                                shortLabels
                                    ? (_soundEnabled
                                          ? 'Suara: Nyala'
                                          : 'Suara: Mati')
                                    : 'Suara Notifikasi: ${_soundEnabled ? 'Nyala' : 'Mati'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Tooltip(
                            message: 'Segarkan Sekarang',
                            child: MobileAsyncActionButton(
                              key: const Key('order-refresh'),
                              label: Text(
                                shortLabels ? 'Segarkan' : 'Segarkan Sekarang',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onAction: _refreshNow,
                              isSuccessful: () =>
                                  !_isLive || _loadError == null,
                              buttonStyle: FilledButton.styleFrom(
                                backgroundColor: AdminColors.primary,
                                foregroundColor: Colors.white,
                                padding: buttonPadding,
                                textStyle: buttonTextStyle,
                                visualDensity: VisualDensity.compact,
                              ),
                              icon: const Icon(Icons.refresh, size: 17),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Text(
                      'Terakhir diperbarui ${formatWibTime(_lastRefreshedAt)}',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: AdminColors.muted),
                    ),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildMetrics(
    int completedCount,
    int completedRevenue, {
    bool wide = false,
  }) {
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

    if (wide) {
      return Row(
        children: [
          for (var index = 0; index < metrics.length; index++) ...[
            if (index > 0) const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                key: Key('order-metric-$index'),
                height: 100,
                child: _OrderMetricCard(metric: metrics[index]),
              ),
            ),
          ],
        ],
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: metrics.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        mainAxisExtent: 112,
      ),
      itemBuilder: (context, index) => SizedBox(
        key: Key('order-metric-$index'),
        child: _OrderMetricCard(metric: metrics[index]),
      ),
    );
  }

  Widget _buildFilters({bool compact = false}) {
    final filters = <(String, OnlineOrderStatus?)>[
      ('Semua', null),
      ('Menunggu Konfirmasi', OnlineOrderStatus.menungguKonfirmasi),
      ('Diproses', OnlineOrderStatus.diproses),
      ('Diantar', OnlineOrderStatus.diantar),
      ('Selesai', OnlineOrderStatus.selesai),
    ];

    if (compact) {
      return Material(
        color: Colors.transparent,
        child: Column(
          children: [
            SizedBox(
              height: 32,
              child: SingleChildScrollView(
                key: const Key('order-status-filter-scroll'),
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var index = 0; index < filters.length; index++) ...[
                      Builder(
                        builder: (context) {
                          final (label, status) = filters[index];
                          final selected = _statusFilter == status;
                          return ChoiceChip(
                            key: Key('order-filter-${status?.name ?? 'all'}'),
                            label: Text(
                              '$label · ${status == null ? _orders.length : _countForStatus(status)}',
                            ),
                            selected: selected,
                            onSelected: (_) =>
                                setState(() => _statusFilter = status),
                            selectedColor: AdminColors.primary,
                            labelStyle: TextStyle(
                              color: selected ? Colors.white : AdminColors.text,
                              fontWeight: FontWeight.w600,
                              fontSize: 11,
                            ),
                            visualDensity: VisualDensity.compact,
                          );
                        },
                      ),
                      if (index < filters.length - 1) const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(flex: 2, child: _buildSearchField()),
                const SizedBox(width: 8),
                Expanded(child: _buildTypeDropdown()),
                const SizedBox(width: 8),
                Expanded(child: _buildPaymentDropdown()),
              ],
            ),
          ],
        ),
      );
    }

    return AdminSectionCard(
      title: 'Filter & Pencarian',
      subtitle:
          'Cari pesanan berdasarkan nomor, nama pelanggan, atau WhatsApp.',
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            key: const Key('order-status-filter-scroll'),
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var index = 0; index < filters.length; index++) ...[
                  Builder(
                    builder: (context) {
                      final (label, status) = filters[index];
                      final selected = _statusFilter == status;
                      return ChoiceChip(
                        key: Key('order-filter-${status?.name ?? 'all'}'),
                        label: Text(
                          '$label · ${status == null ? _orders.length : _countForStatus(status)}',
                        ),
                        selected: selected,
                        onSelected: (_) =>
                            setState(() => _statusFilter = status),
                        selectedColor: AdminColors.primary,
                        labelStyle: TextStyle(
                          color: selected ? Colors.white : AdminColors.text,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                        visualDensity: VisualDensity.compact,
                        side: BorderSide(
                          color: selected
                              ? AdminColors.primary
                              : AdminColors.border,
                        ),
                      );
                    },
                  ),
                  if (index < filters.length - 1) const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          _buildSearchField(),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _buildTypeDropdown()),
              const SizedBox(width: 10),
              Expanded(child: _buildPaymentDropdown()),
            ],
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
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Jenis Pesanan',
        isDense: true,
      ),
      items: const [
        DropdownMenuItem(
          value: _OrderTypeFilter.all,
          child: Text(
            'Semua Jenis',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DropdownMenuItem(
          value: _OrderTypeFilter.delivery,
          child: Text(
            'Delivery Saja',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DropdownMenuItem(
          value: _OrderTypeFilter.pickup,
          child: Text(
            'Pickup Saja',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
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
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Metode Bayar',
        isDense: true,
      ),
      items: const [
        DropdownMenuItem(
          value: _PaymentFilter.all,
          child: Text(
            'Semua Metode',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        DropdownMenuItem(
          value: _PaymentFilter.qris,
          child: Text('QRIS', maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        DropdownMenuItem(
          value: _PaymentFilter.cash,
          child: Text('Cash', maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
      onChanged: (value) {
        if (value != null) setState(() => _paymentFilter = value);
      },
    );
  }

  Widget _buildOrdersList({bool expanded = false}) {
    final orders = _visibleOrders;
    return AdminSectionCard(
      title: 'Daftar Pesanan Pelanggan',
      subtitle: '${orders.length} pesanan ditampilkan',
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
      child: orders.isEmpty
          ? expanded
                ? const Expanded(child: _EmptyOrders())
                : const _EmptyOrders()
          : expanded
          ? Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.only(bottom: 8),
                itemCount: orders.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) => _OrderCard(
                  order: orders[index],
                  refreshedAt: _lastRefreshedAt,
                  onDetail: () => _showOrderDetail(orders[index]),
                  onProcess:
                      orders[index].status ==
                          OnlineOrderStatus.menungguKonfirmasi
                      ? () => _showOrderDetail(orders[index])
                      : null,
                  onResendWhatsApp: () => _resendDriverWhatsApp(orders[index]),
                ),
              ),
            )
          : Column(
              children: [
                for (var index = 0; index < orders.length; index++) ...[
                  _OrderCard(
                    order: orders[index],
                    refreshedAt: _lastRefreshedAt,
                    onDetail: () => _showOrderDetail(orders[index]),
                    onProcess:
                        orders[index].status ==
                            OnlineOrderStatus.menungguKonfirmasi
                        ? () => _showOrderDetail(orders[index])
                        : null,
                    onResendWhatsApp: () =>
                        _resendDriverWhatsApp(orders[index]),
                  ),
                  if (index < orders.length - 1) const SizedBox(height: 10),
                ],
              ],
            ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({
    required this.order,
    required this.refreshedAt,
    required this.onDetail,
    this.onProcess,
    this.onResendWhatsApp,
  });

  final OnlineOrder order;
  final DateTime refreshedAt;
  final VoidCallback onDetail;
  final VoidCallback? onProcess;
  final VoidCallback? onResendWhatsApp;

  String get _itemSummary {
    if (order.items.isEmpty) return 'Belum ada rincian item';
    final shown = order.items
        .take(3)
        .map((item) => '${item.quantity}x ${item.name}')
        .toList();
    final remaining = order.items.length - shown.length;
    return remaining > 0
        ? '${shown.join(', ')} +$remaining lainnya'
        : shown.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final isPending = order.status == OnlineOrderStatus.menungguKonfirmasi;
    final createdAt = order.timestamps.createdAt;
    final timeLabel =
        '${formatWibTime(createdAt)} · '
        '${formatRelativeDuration(createdAt, now: refreshedAt)}';

    return Card(
      key: Key('order-card-${order.orderNumber}'),
      margin: EdgeInsets.zero,
      color: isPending ? const Color(0xFFFFF8F1) : AdminColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isPending ? const Color(0xFFF1D4BD) : AdminColors.border,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final maxBadgeWidth = constraints.maxWidth * 0.65;
                return Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          if (isPending) ...[
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: AdminColors.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Text(
                              order.orderNumber,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AdminColors.primary,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxBadgeWidth),
                      child: _OrderStatusBadge(order: order),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                const Icon(
                  Icons.person_outline,
                  size: 15,
                  color: AdminColors.muted,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    order.customerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AdminColors.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                _OrderTypeBadge(type: order.type),
              ],
            ),
            const SizedBox(height: 5),
            Row(
              children: [
                const Icon(
                  Icons.payments_outlined,
                  size: 14,
                  color: AdminColors.muted,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    order.paymentLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AdminColors.muted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.receipt_long_outlined,
                    size: 14,
                    color: AdminColors.muted,
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    _itemSummary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AdminColors.muted,
                      fontSize: 11.5,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            const Divider(height: 1, color: AdminColors.border),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _formatRupiah(order.totalPayment),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AdminColors.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        timeLabel,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AdminColors.muted,
                          fontSize: 10.5,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  key: Key('order-detail-${order.orderNumber}'),
                  onPressed: onDetail,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AdminColors.primary,
                    side: const BorderSide(color: AdminColors.border),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 34),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    textStyle: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Detail'),
                ),
                if (onProcess != null) ...[
                  const SizedBox(width: 6),
                  FilledButton(
                    key: Key('order-process-${order.orderNumber}'),
                    onPressed: onProcess,
                    style: FilledButton.styleFrom(
                      backgroundColor: AdminColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 34),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      textStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text('Proses'),
                  ),
                ],
                if (order.status == OnlineOrderStatus.diantar &&
                    order.type == OnlineOrderType.delivery &&
                    order.driverWhatsApp != null &&
                    onResendWhatsApp != null) ...[
                  const SizedBox(width: 6),
                  IconButton(
                    key: Key('order-resend-wa-${order.orderNumber}'),
                    tooltip: 'Kirim Ulang Sharelock WA',
                    visualDensity: VisualDensity.compact,
                    onPressed: onResendWhatsApp,
                    icon: const Icon(
                      Icons.chat_bubble_outline,
                      size: 18,
                      color: AdminColors.green,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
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
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: metric.background,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(metric.icon, color: metric.color, size: 14),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: metric.background,
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Text(
                        metric.badge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: metric.color,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              metric.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AdminColors.muted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                height: 1.15,
              ),
            ),
            const Spacer(),
            Text(
              metric.value,
              style: const TextStyle(
                color: AdminColors.text,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                height: 1.05,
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
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        order.currentStatusLabel,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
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

class _OrderDetailDrawer extends StatefulWidget {
  const _OrderDetailDrawer({
    required this.order,
    required this.onOrderChanged,
    this.onPersistTransition,
    this.onPersistCashPayment,
  this.onPersistQrisPayment,
    this.onFetchDrivers,
    this.onAssignDriverAndDispatch,
  });

  final OnlineOrder order;
  final ValueChanged<OnlineOrder> onOrderChanged;

  /// Menyimpan transisi ke Supabase. Null pada mode demo.
  final Future<void> Function(
    OnlineOrder order,
    OnlineOrderStatus nextStatus,
    String? rejectionReason,
  )?
  onPersistTransition;
  final Future<void> Function(OnlineOrder order)? onPersistCashPayment;
  final Future<void> Function(OnlineOrder order)? onPersistQrisPayment;
  final Future<List<OjekDriverModel>> Function()? onFetchDrivers;
  final Future<void> Function(OnlineOrder order, String driverId)?
  onAssignDriverAndDispatch;

  @override
  State<_OrderDetailDrawer> createState() => _OrderDetailDrawerState();
}

class _OrderDetailDrawerState extends State<_OrderDetailDrawer> {
  final GlobalKey<ScaffoldMessengerState> _drawerMessengerKey =
      GlobalKey<ScaffoldMessengerState>();
  late OnlineOrder _order;
  bool _isConfirmingPayment = false;

  @override
  void initState() {
    super.initState();
    _order = widget.order;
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

    final updatedOrder = _order.transitionTo(
      nextStatus,
      rejectionReason: rejectionReason,
    );

    // Delivery baru harus punya ojek sebelum dikirim. Minta pilihannya lebih
    // dulu bila belum ada; tanpa driver tombol tetap bisa dipakai tetapi
    // pengguna diminta menetapkan ojek sebelum status DIANTAR disimpan.
    var finalOrder = updatedOrder;
    if (nextStatus == OnlineOrderStatus.diantar &&
        _order.type == OnlineOrderType.delivery &&
        _order.ojekId == null) {
      final driverId = await _pickDriverForDispatch();
      if (driverId == null) {
        if (!mounted) return;
        _drawerMessengerKey.currentState?.showSnackBar(
          const SnackBar(
            content: Text(
              'Pilih ojek terlebih dahulu sebelum memulai pengiriman.',
            ),
          ),
        );
        return;
      }
      final persisted = await _persistDriverAndDispatch(_order, driverId);
      if (persisted == null) return;
      finalOrder = persisted;
      if (!mounted) return;
      widget.onOrderChanged(persisted);
      setState(() => _order = persisted);
      await _openDriverWhatsApp(persisted);
      return;
    }

    final persist = widget.onPersistTransition;
    if (persist != null && _order.id != null) {
      try {
        await persist(_order, nextStatus, rejectionReason);
      } catch (error) {
        if (!mounted) return;
        _drawerMessengerKey.currentState?.showSnackBar(
          SnackBar(
            content: Text(
              'Status gagal disimpan: ${friendlyErrorMessage(error)}',
            ),
            backgroundColor: const Color(0xFFB3261E),
          ),
        );
        return;
      }
    }

    if (!mounted) return;
    widget.onOrderChanged(finalOrder);
    setState(() => _order = finalOrder);
  }

  /// Meminta kasir memilih ojek dan menyimpan penugasan + status DIANTAR.
  /// Mengembalikan pesanan yang sudah diperbarui, atau null bila dibatalkan.
  Future<OnlineOrder?> _persistDriverAndDispatch(
    OnlineOrder order,
    String driverId,
  ) async {
    final persistDriver = widget.onAssignDriverAndDispatch;
    if (persistDriver == null) return null;
    try {
      await persistDriver(order, driverId);
    } catch (error) {
      if (!mounted) return null;
      _drawerMessengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text(
            'Penugasan ojek gagal disimpan: ${friendlyErrorMessage(error)}',
          ),
          backgroundColor: const Color(0xFFB3261E),
        ),
      );
      return null;
    }
    return order.transitionTo(OnlineOrderStatus.diantar);
  }

  /// Memilih ojek dari daftar yang tersedia (online & tidak sibuk).
  Future<String?> _pickDriverForDispatch() async {
    final fetchDrivers = widget.onFetchDrivers;
    if (fetchDrivers == null) {
      final manual = await showDialog<String>(
        context: context,
        builder: (dialogContext) => const _PickDriverDialog(),
      );
      return manual;
    }
    try {
      final drivers = await fetchDrivers();
      if (!mounted) return null;
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) => _PickDriverDialog(drivers: drivers),
      );
    } catch (error) {
      if (!mounted) return null;
      _drawerMessengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text(
            'Daftar ojek tidak dapat dimuat: ${friendlyErrorMessage(error)}',
          ),
        ),
      );
      return null;
    }
  }

  /// Membuka WhatsApp kurir dengan pesan + sharelock lokasi.
  Future<void> _openDriverWhatsApp(OnlineOrder order) async {
    final driverName = order.driverName ?? 'Kurir';
    final whatsappNumber = order.driverWhatsApp ?? '';
    if (whatsappNumber.isEmpty) {
      _drawerMessengerKey.currentState?.showSnackBar(
        SnackBar(content: Text('Nomor WhatsApp $driverName tidak tersedia.')),
      );
      return;
    }
    final message = WhatsappDispatchHelper.buildDriverMessage(
      orderNumber: order.orderNumber,
      customerName: order.customerName,
      customerWhatsApp: order.whatsappNumber,
      address: order.address,
      itemLines: order.items.map((item) {
        final parts = <String>['${item.quantity}x ${item.name}'];
        if (item.variations.isNotEmpty) {
          parts.add('(${item.variations.join(', ')})');
        }
        if (item.toppings.isNotEmpty) {
          parts.add('[+${item.toppings.join(', ')}]');
        }
        return parts.join(' ');
      }).toList(),
      paymentLabel: _paymentLabelFor(order),
      amountLabel: _formatRupiah(order.totalPayment),
      mapsLink: WhatsappDispatchHelper.buildMapsLink(
        latitude: order.deliveryLat,
        longitude: order.deliveryLng,
        addressText: order.address,
      ),
    );
    final launched = await WhatsappDispatchHelper.openDriverChat(
      driverWhatsAppNumber: whatsappNumber,
      message: message,
    );
    if (!launched && mounted) {
      _drawerMessengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text(
            'WhatsApp kurir tidak dapat dibuka. Pesanan tetap ditandai sedang dikirim.',
          ),
        ),
      );
    }
  }

  String _paymentLabelFor(OnlineOrder order) {
    if (order.paymentMethod == OnlinePaymentMethod.qris) {
      return order.paymentStatus == OnlinePaymentStatus.lunas
          ? 'Lunas (QRIS)'
          : 'Belum Lunas (QRIS)';
    }
    return order.paymentStatus == OnlinePaymentStatus.lunas
        ? 'Lunas (Tunai)'
        : 'COD / Tunai';
  }

  Future<void> _confirmCashPayment() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Konfirmasi pembayaran tunai?'),
        content: Text(
          'Pastikan pembayaran ${_formatRupiah(_order.totalPayment)} untuk '
          '${_order.orderNumber} sudah diterima. Status pesanan tetap '
          '${_order.currentStatusLabel}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Kembali'),
          ),
          FilledButton(
            key: const Key('confirm-cash-payment'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Ya, Pembayaran Diterima'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isConfirmingPayment = true);
    try {
      final paidOrder = _order.confirmCashPayment();
      final persist = widget.onPersistCashPayment;
      if (persist != null && _order.id != null) {
        await persist(_order);
      }
      if (!mounted) return;
      widget.onOrderChanged(paidOrder);
      setState(() => _order = paidOrder);
    } catch (error) {
      if (!mounted) return;
      _drawerMessengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text(
            'Pembayaran gagal diperbarui: ${friendlyErrorMessage(error)}',
          ),
          backgroundColor: const Color(0xFFB3261E),
        ),
      );
    } finally {
      if (mounted) setState(() => _isConfirmingPayment = false);
    }
  }

  void _showProofImageDialog(String proofUrl) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: AdminColors.surface,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600, maxHeight: 600),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    const Text(
                      'Bukti Pembayaran QRIS',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: InteractiveViewer(
                  child: Image.network(
                    proofUrl,
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return const Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      );
                    },
                    errorBuilder: (_, _, _) => const Center(
                      child: Icon(Icons.broken_image, color: AdminColors.muted),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmQrisPayment() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Verifikasi bukti pembayaran QRIS?'),
        content: Text(
          'Pastikan bukti transfer ${_formatRupiah(_order.totalPayment)} untuk '
          '${_order.orderNumber} sudah valid. Status pesanan tetap '
          '${_order.currentStatusLabel}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Kembali'),
          ),
          FilledButton(
            key: const Key('confirm-qris-payment'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Ya, Verifikasi'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isConfirmingPayment = true);
    try {
      final paidOrder = _order.confirmQrisPayment();
      final persist = widget.onPersistQrisPayment;
      if (persist != null && _order.id != null) {
        await persist(_order);
      }
      if (!mounted) return;
      widget.onOrderChanged(paidOrder);
      setState(() => _order = paidOrder);
    } catch (error) {
      if (!mounted) return;
      _drawerMessengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text(
            'Pembayaran gagal diperbarui: ${friendlyErrorMessage(error)}',
          ),
          backgroundColor: const Color(0xFFB3261E),
        ),
      );
    } finally {
      if (mounted) setState(() => _isConfirmingPayment = false);
    }
  }

  Future<void> _openWhatsApp() async {
    final digits = _order.whatsappNumber.replaceAll(RegExp(r'\D'), '');
    final internationalNumber = digits.startsWith('0')
        ? '62${digits.substring(1)}'
        : digits;
    final launched = await launchUrl(
      Uri.https('wa.me', '/$internationalNumber'),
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
    OnlineOrderStatus.diantar =>
      _order.canConfirmCashPayment
          ? 'Selesaikan & Konfirmasi Tunai'
          : 'Selesaikan Pesanan',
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
            value: _order.distanceKm == null
                ? '- km'
                : '${_order.distanceKm!.toStringAsFixed(1).replaceFirst('.', ',')} km',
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
         if (_order.isPreorder)
           _DetailLine(label: 'Pre-Order', value: 'PO (diproses saat gerai buka)'),
        _DetailLine(
          label: 'Subtotal Menu',
          value: _formatRupiah(_order.subtotalMenu),
        ),
        _DetailLine(
          label: 'Ongkos Kirim',
          value: _formatRupiah(_order.deliveryFee),
        ),
        _DetailLine(
          label: 'Total Pembayaran',
          value: _formatRupiah(_order.totalPayment),
          isEmphasized: true,
        ),
        if (_order.paymentProofUrl != null &&
            _order.paymentProofUrl!.isNotEmpty) ...[
          const SizedBox(height: 8),
          const Text(
            'Bukti Pembayaran QRIS',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              _order.paymentProofUrl!,
              width: 200,
              height: 200,
              fit: BoxFit.contain,
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return Container(
                  width: 200,
                  height: 200,
                  color: AdminColors.soft,
                  child: const Center(
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                );
              },
              errorBuilder: (_, _, _) => Container(
                width: 200,
                height: 200,
                color: AdminColors.soft,
                child: const Icon(Icons.broken_image, color: AdminColors.muted),
              ),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _showProofImageDialog(_order.paymentProofUrl!),
            icon: const Icon(Icons.zoom_in, size: 18),
            label: const Text('Perbesar Bukti'),
          ),
        ] else if (_order.paymentMethod == OnlinePaymentMethod.qris) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AdminColors.soft,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AdminColors.border),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline, color: AdminColors.muted, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Pelanggan belum mengunggah bukti transfer.',
                    style: TextStyle(color: AdminColors.muted, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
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
              if (_order.canConfirmCashPayment)
                OutlinedButton.icon(
                  key: const Key('order-confirm-cash-payment'),
                  onPressed: _isConfirmingPayment ? null : _confirmCashPayment,
                  icon: _isConfirmingPayment
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.payments_outlined, size: 18),
                  label: const Text('Konfirmasi Pembayaran Tunai'),
                ),
              if (_order.canConfirmQrisPayment)
                OutlinedButton.icon(
                  key: const Key('order-confirm-qris-payment'),
                  onPressed: _isConfirmingPayment ? null : _confirmQrisPayment,
                  icon: _isConfirmingPayment
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.verified_outlined, size: 18),
                  label: const Text('Verifikasi Pembayaran QRIS'),
                ),
              if (_order.status == OnlineOrderStatus.diantar &&
                  _order.type == OnlineOrderType.delivery &&
                  _order.driverWhatsApp != null)
                TextButton.icon(
                  key: const Key('order-resend-driver-wa'),
                  onPressed: () => _openDriverWhatsApp(_order),
                  icon: const Icon(Icons.chat_bubble_outline, size: 18),
                  label: const Text('Kirim Ulang Sharelock WA'),
                ),
              if (_order.status == OnlineOrderStatus.menungguKonfirmasi)
                TextButton.icon(
                  key: const Key('order-action-reject'),
                  onPressed: () =>
                      _performTransition(OnlineOrderStatus.ditolak),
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
                onPressed: () => _performTransition(actionStatus),
                icon: Icon(switch (actionStatus) {
                  OnlineOrderStatus.diproses => Icons.soup_kitchen_outlined,
                  OnlineOrderStatus.diantar => Icons.delivery_dining_outlined,
                  _ => Icons.task_alt,
                }),
                label: Text(actionLabel),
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

class _PickDriverDialog extends StatefulWidget {
  const _PickDriverDialog({this.drivers = const []});

  /// Daftar ojek tersedia. Kosong pada mode demo (tanpa Supabase).
  final List<OjekDriverModel> drivers;

  @override
  State<_PickDriverDialog> createState() => _PickDriverDialogState();
}

class _PickDriverDialogState extends State<_PickDriverDialog> {
  String? _selectedDriverId;

  Widget _driverTile(OjekDriverModel driver) {
    final selected = _selectedDriverId == driver.id;
    return ListTile(
      dense: true,
      selected: selected,
      selectedTileColor: AdminColors.primary.withValues(alpha: .08),
      leading: Icon(
        driver.isAvailable ? Icons.motorcycle : Icons.motorcycle_outlined,
        color: selected ? AdminColors.primary : AdminColors.muted,
      ),
      title: Text(driver.name),
      subtitle: Text(
        '${driver.statusLabel}'
        '${driver.vehiclePlate != null ? ' • ${driver.vehiclePlate}' : ''}',
      ),
      trailing: Icon(
        selected ? Icons.check_circle : Icons.radio_button_unchecked,
        color: selected ? AdminColors.primary : AdminColors.muted,
      ),
      onTap: () => setState(() => _selectedDriverId = driver.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final drivers = widget.drivers;
    final available = drivers.where((driver) => driver.isAvailable).toList();
    final unavailable = drivers.where((driver) => !driver.isAvailable).toList();

    return AlertDialog(
      title: const Text('Pilih Ojek / Driver'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pilih kurir yang akan mengantar pesanan ini.',
            style: TextStyle(color: AdminColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          if (drivers.isEmpty)
            const Text(
              'Belum ada ojek terdaftar. Tambahkan ojek di settings admin.',
            )
          else ...[
            if (available.isNotEmpty) ...[
              Text(
                'Siap Antar',
                style: TextStyle(
                  color: AdminColors.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              ...available.map(_driverTile),
            ],
            if (unavailable.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Tidak Tersedia',
                style: TextStyle(
                  color: AdminColors.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              ...unavailable.map(_driverTile),
            ],
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('confirm-pick-driver'),
          onPressed: _selectedDriverId == null
              ? null
              : () => Navigator.of(context).pop(_selectedDriverId),
          child: const Text('Pakai Ojek Ini'),
        ),
      ],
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
      'Menunggu Konfirmasi',
      'Diproses di Dapur',
      order.type == OnlineOrderType.pickup ? 'Siap Diambil' : 'Diantar Kurir',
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
