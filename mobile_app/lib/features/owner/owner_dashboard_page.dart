import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/data/models/owner_sales_models.dart';
import 'package:lapak_jajanan/data/services/supabase_service.dart';
import 'package:lapak_jajanan/features/shared/widgets/update_available_banner.dart';

import '../../core/theme/owner_theme.dart';
import '../../data/models/analytics_models.dart';
import 'owner_analytics_page.dart';
import 'sales_report_page.dart';
import 'transaction_report_page.dart';
import 'owner_analytics.dart';
import 'owner_analytics_controller.dart';
import 'widgets/custom_charts.dart';
import 'widgets/kpi_card.dart';
import 'widgets/owner_shell.dart';
import '../shared/widgets/mobile_motion.dart';

class OwnerDashboardPage extends StatelessWidget {
  const OwnerDashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final path = GoRouterState.of(context).uri.path;
    final selectedMenuIndex = OwnerShell.navItems.indexWhere(
      (item) => item.path == path,
    );
    final pages = [
      _OwnerDashboardContent(
        onNavigateToTransactions: () => context.go('/owner/transactions'),
      ),
      const SalesReportPage(),
      const TransactionReportPage(),
      const OwnerAnalyticsPage(title: 'Laporan Metode Pembayaran'),
      const OwnerAnalyticsPage(title: 'Laporan Jenis Pesanan'),
      const OwnerAnalyticsPage(title: 'Monitoring Operasional'),
      const OwnerAnalyticsPage(title: 'Analitik Owner'),
    ];

    return OwnerShell(
      selectedIndex: selectedMenuIndex < 0 ? 0 : selectedMenuIndex,
      onSelectMenu: (index) => context.go(OwnerShell.navItems[index].path),
      child: pages[selectedMenuIndex < 0 ? 0 : selectedMenuIndex],
    );
  }
}

class _OwnerDashboardContent extends ConsumerStatefulWidget {
  final VoidCallback onNavigateToTransactions;

  const _OwnerDashboardContent({required this.onNavigateToTransactions});

  @override
  ConsumerState<_OwnerDashboardContent> createState() =>
      _OwnerDashboardContentState();
}

class _OwnerDashboardContentState
    extends ConsumerState<_OwnerDashboardContent> {
  int _selectedPreset = 1;
  bool _isRefreshing = false;
  bool _didSelectCustomPeriod = false;
  SalesDateRange _period = SalesDateRange.lastSevenDays();
  OwnerSalesSummary _summary = const OwnerSalesSummary.empty();
  List<TopMenuItem> _topMenus = const [];
  List<TransactionRecord> _recentTransactions = const [];
  Object? _loadError;
  int _requestVersion = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSales());
  }

  Future<void> _loadSales() async {
    if (!AppConfig.isConfigured) return;
    final requestVersion = ++_requestVersion;
    setState(() {
      _summary = const OwnerSalesSummary.empty();
      _topMenus = const [];
      _recentTransactions = const [];
      _isRefreshing = true;
      _loadError = null;
    });
    try {
      final service = ref.read(supabaseServiceProvider);
      final results = await Future.wait([
        service.fetchSalesOrders(
          start: _period.start,
          endExclusive: _period.endExclusive,
        ),
        service.fetchTopMenuItems(
          start: _period.start,
          endExclusive: _period.endExclusive,
        ),
        service.fetchRecentOrders(),
      ]);
      final orders = results[0];
      final topItems = results[1];
      final recentOrders = results[2];
      final summary = OwnerSalesSummary.fromOrders(orders, period: _period);
      if (!mounted || requestVersion != _requestVersion) return;
      setState(() {
        _summary = summary;
        _topMenus = _buildTopMenus(topItems);
        _recentTransactions = recentOrders
            .map(_transactionFromOrder)
            .toList(growable: false);
        _isRefreshing = false;
      });
    } catch (error) {
      if (!mounted || requestVersion != _requestVersion) return;
      setState(() {
        _loadError = error;
        _isRefreshing = false;
      });
    }
  }

  void _selectPreset(int index) {
    final now = DateTime.now();
    setState(() {
      _selectedPreset = index;
      _period = switch (index) {
        0 => SalesDateRange.today(now),
        1 => SalesDateRange.lastSevenDays(now),
        _ => SalesDateRange.thisMonth(now),
      };
    });
    unawaited(_loadSales());
  }

  Future<void> _selectCustomPeriod() async {
    _didSelectCustomPeriod = false;
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(
        start: _period.start,
        end: _period.endExclusive.subtract(const Duration(days: 1)),
      ),
    );
    if (selected == null || !mounted) return;
    _didSelectCustomPeriod = true;
    setState(() {
      _selectedPreset = -1;
      _period = SalesDateRange.custom(selected.start, selected.end);
    });
    await _loadSales();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 960;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const DashboardUpdateBanner(),
        _buildHeaderBanner(),
        if (!AppConfig.isConfigured) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: OwnerColors.secondaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Text(
              'Hubungkan Supabase untuk memuat data penjualan owner.',
              style: TextStyle(color: OwnerColors.onSecondaryContainer),
            ),
          ),
        ],
        if (_loadError != null) ...[
          const SizedBox(height: 8),
          Material(
            color: OwnerColors.errorContainer,
            borderRadius: BorderRadius.all(Radius.circular(10)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(child: Text('Gagal memuat penjualan: $_loadError')),
                  MobileAsyncActionButton(
                    onAction: _loadSales,
                    isSuccessful: () => _loadError == null,
                    label: const Text('Coba lagi'),
                    style: ActionButtonStyle.text,
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),

        // 4 Metrik Finansial & Operasional Utama
        LayoutBuilder(
          builder: (context, constraints) {
            final crossAxisCount = constraints.maxWidth >= 900
                ? 4
                : constraints.maxWidth >= 560
                ? 2
                : 1;
            return GridView.count(
              crossAxisCount: crossAxisCount,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              mainAxisExtent: 280,
              children: [
                MobileStaggeredItem(
                  index: 0,
                  child: KpiMetricCard(
                    title: 'Total Penjualan (Gross)',
                    value: _loadError == null
                        ? formatRupiah(_summary.grossSales)
                        : '—',
                    badgeText: '${_summary.transactions}',
                    badgeSubtext: 'transaksi berhasil',
                    footerLeft: 'Periode: ${_period.label}',
                    footerRight: 'Produk',
                    icon: Icons.payments_rounded,
                  ),
                ),
                MobileStaggeredItem(
                  index: 1,
                  child: KpiMetricCard(
                    title: 'Pendapatan Bersih (Net)',
                    value: _loadError == null
                        ? formatRupiah(_summary.netRevenue)
                        : '—',
                    valueColor: OwnerColors.primary,
                    badgeText: 'Produk',
                    badgeSubtext: 'di luar ongkos kirim',
                    footerLeft: 'Ongkir terpisah',
                    footerRight: _loadError == null
                        ? formatRupiah(_summary.shippingFees)
                        : '—',
                    footerRightColor: OwnerColors.onSurface,
                    icon: Icons.account_balance_wallet_rounded,
                    iconBgColor: OwnerColors.tertiaryFixed,
                    iconColor: OwnerColors.onTertiaryFixedVariant,
                  ),
                ),
                MobileStaggeredItem(
                  index: 2,
                  child: KpiMetricCard(
                    title: 'Jumlah Transaksi',
                    value: _loadError == null
                        ? '${_summary.transactions}'
                        : '—',
                    badgeText: _period.label,
                    badgeSubtext: 'transaksi berbayar',
                    footerLeft: 'Rata-rata per nota',
                    footerRight: _loadError != null
                        ? '—'
                        : formatRupiah(
                            _summary.transactions == 0
                                ? 0
                                : _summary.netRevenue / _summary.transactions,
                          ),
                    footerRightColor: OwnerColors.onSurface,
                    icon: Icons.receipt_long_rounded,
                    iconBgColor: OwnerColors.surfaceContainerHigh,
                    iconColor: OwnerColors.secondary,
                  ),
                ),
                MobileStaggeredItem(
                  index: 3,
                  child: KpiMetricCard(
                    title: 'Total Ongkos Kirim',
                    value: _loadError == null
                        ? formatRupiah(_summary.shippingFees)
                        : '—',
                    badgeText: 'Terpisah',
                    badgeSubtext: 'bukan pendapatan produk',
                    footerLeft: 'Periode: ${_period.label}',
                    footerRight: '${_summary.transactions} transaksi',
                    icon: Icons.restaurant_rounded,
                    iconBgColor: OwnerColors.secondaryContainer,
                    iconColor: OwnerColors.onSecondaryContainer,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),

        _buildTrendChartSection(),
        const SizedBox(height: 20),

        if (isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 5, child: _buildLeftPaymentAndOrderColumn()),
              const SizedBox(width: 20),
              Expanded(flex: 7, child: _buildTop5MenuCard()),
            ],
          )
        else ...[
          _buildLeftPaymentAndOrderColumn(),
          const SizedBox(height: 20),
          _buildTop5MenuCard(),
        ],
        const SizedBox(height: 20),

        _buildRecentTransactionsCard(),
      ],
    );
  }

  Widget _buildHeaderBanner() {
    final presets = ['Hari Ini', '7 Hari Terakhir', 'Bulan Ini'];

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      runSpacing: 12,
      spacing: 16,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'RINGKASAN EKSEKUTIF',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: OwnerColors.primary,
                    letterSpacing: 0.8,
                  ),
                ),
                SizedBox(width: 8),
                CircleAvatar(
                  radius: 2.5,
                  backgroundColor: OwnerColors.outlineVariant,
                ),
                SizedBox(width: 8),
                Text(
                  'Periode laporan: ${_period.label}',
                  style: TextStyle(
                    fontSize: 12,
                    color: OwnerColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            SizedBox(height: 4),
            Text(
              'Dashboard Eksekutif Kinerja Usaha',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                color: OwnerColors.onSurface,
                letterSpacing: -0.4,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'Pemantauan real-time performa finansial, volume penjualan, dan tren operasional gabungan Lapak Jajan (Gerai Tebet & Pasar Kuliner).',
              style: TextStyle(
                fontSize: 13.5,
                color: OwnerColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: OwnerColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ...List.generate(presets.length, (i) {
                final active = _selectedPreset == i;
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _selectPreset(i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: active
                          ? OwnerColors.surfaceContainerLowest
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      presets[i],
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                        color: active
                            ? OwnerColors.primary
                            : OwnerColors.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              }),
              MobileAsyncActionButton(
                onAction: _selectCustomPeriod,
                isSuccessful: () =>
                    _didSelectCustomPeriod && _loadError == null,
                icon: const Icon(Icons.calendar_month_rounded, size: 15),
                label: Text(_period.label),
                style: ActionButtonStyle.outlined,
              ),
              MobileAsyncActionButton(
                onAction: _loadSales,
                isSuccessful: () => _loadError == null,
                enabled: !_isRefreshing,
                buttonStyle: FilledButton.styleFrom(
                  backgroundColor: OwnerColors.primary,
                  foregroundColor: OwnerColors.onPrimary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                ),
                icon: const Icon(Icons.sync_rounded, size: 16),
                label: const Text('Refresh'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTrendChartSection() {
    final dailySales = _loadError == null
        ? _summary.dailySales
        : const <DailySalesSummary>[];
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: OwnerColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tren Penjualan Harian — ${_period.label}',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: OwnerColors.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Penjualan memakai subtotal produk tanpa ongkir. Skema belum mencatat potongan, sehingga penjualan dan pendapatan setara.',
            style: TextStyle(fontSize: 12, color: OwnerColors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          if (dailySales.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text('Tidak ada transaksi berhasil pada periode ini.'),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowColor: WidgetStateProperty.all(
                  OwnerColors.surfaceContainerLow,
                ),
                columns: const [
                  DataColumn(label: Text('Tanggal')),
                  DataColumn(label: Text('Transaksi'), numeric: true),
                  DataColumn(label: Text('Total Penjualan'), numeric: true),
                  DataColumn(label: Text('Pendapatan Bersih'), numeric: true),
                ],
                rows: dailySales.map((day) {
                  return DataRow(
                    cells: [
                      DataCell(
                        Text(
                          formatTanggalIndonesia(
                            day.date,
                            includeWeekday: true,
                          ),
                        ),
                      ),
                      DataCell(Text('${day.transactions}')),
                      DataCell(Text(formatRupiah(day.grossSales))),
                      DataCell(Text(formatRupiah(day.netRevenue))),
                    ],
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLeftPaymentAndOrderColumn() {
    final analytics = ref.watch(ownerAnalyticsProvider).analytics;
    final qris = analytics.paymentMethods[OwnerPaymentMethod.qris]!;
    final cash = analytics.paymentMethods[OwnerPaymentMethod.cash]!;
    final delivery = analytics.orderTypes[OwnerOrderType.delivery]!;
    final pickup = analytics.orderTypes[OwnerOrderType.pickup]!;
    final qrisPercent = analytics.completedOrderCount == 0
        ? 0
        : (qris.orderCount * 100 / analytics.completedOrderCount).round();
    final deliveryPercent = analytics.completedOrderCount == 0
        ? 0
        : (delivery.orderCount * 100 / analytics.completedOrderCount).round();
    final pickupPercent = analytics.completedOrderCount == 0
        ? 0
        : (pickup.orderCount * 100 / analytics.completedOrderCount).round();
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: OwnerColors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.payments_rounded,
                        color: OwnerColors.primary,
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Metode Pembayaran',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: OwnerColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${analytics.completedOrderCount} Transaksi',
                      style: TextStyle(
                        fontSize: 11,
                        color: OwnerColors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: OwnerColors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final methodRows = Column(
                      children: [
                        _paymentMethodRow(
                          color: OwnerColors.primary,
                          title: 'QRIS Dinamis',
                          amount: formatRupiah(qris.revenue.round()),
                          subLeft: '${qris.orderCount} transaksi',
                          subRight: '$qrisPercent%',
                          progress: qrisPercent / 100,
                        ),
                        const SizedBox(height: 10),
                        _paymentMethodRow(
                          color: OwnerColors.secondary,
                          title: 'Tunai / Cash Kasir',
                          amount: formatRupiah(cash.revenue.round()),
                          subLeft: '${cash.orderCount} transaksi',
                          subRight: '${100 - qrisPercent}%',
                          progress: cash.orderCount == 0
                              ? 0
                              : cash.orderCount / analytics.completedOrderCount,
                        ),
                      ],
                    );
                    final chart = DonutPaymentChart(
                      primaryPercent: qrisPercent.toDouble(),
                      centerTitle: '$qrisPercent%',
                      centerSubtitle: 'QRIS',
                    );
                    if (constraints.maxWidth < 480) {
                      return Column(
                        children: [
                          chart,
                          const SizedBox(height: 14),
                          methodRows,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        chart,
                        const SizedBox(width: 14),
                        Expanded(child: methodRows),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              const Wrap(
                spacing: 8,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    'Non-Tunai mencakup QRIS BCA, GoPay, OVO, ShopeePay',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: OwnerColors.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    'Cashless Dominan',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: OwnerColors.primary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: OwnerColors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.two_wheeler_rounded,
                        color: OwnerColors.tertiary,
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Jenis Pesanan',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: OwnerColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Total ${analytics.completedOrderCount} Pesanan',
                      style: TextStyle(
                        fontSize: 11,
                        color: OwnerColors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    'Delivery Online ($deliveryPercent%)',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'Pickup Mandiri ($pickupPercent%)',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: SizedBox(
                  height: 16,
                  child: Row(
                    children: [
                      Expanded(
                        flex: deliveryPercent == 0 ? 1 : deliveryPercent,
                        child: Container(
                          color: OwnerColors.primary,
                          alignment: Alignment.center,
                          child: Text(
                            '$deliveryPercent%',
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: pickupPercent == 0 ? 1 : pickupPercent,
                        child: Container(
                          color: OwnerColors.tertiary,
                          alignment: Alignment.center,
                          child: Text(
                            '$pickupPercent%',
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cardWidth = constraints.maxWidth < 460
                      ? constraints.maxWidth
                      : (constraints.maxWidth - 10) / 2;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      SizedBox(
                        width: cardWidth,
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: OwnerColors.secondaryContainer.withValues(
                              alpha: 0.45,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Pesan Antar (Grab/Go/Web)',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: OwnerColors.onSurfaceVariant,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                formatRupiah(delivery.revenue.round()),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: OwnerColors.primary,
                                ),
                              ),
                              Text(
                                '${delivery.orderCount} pesanan selesai',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: OwnerColors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(
                        width: cardWidth,
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: OwnerColors.tertiaryFixed.withValues(
                              alpha: 0.35,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Bawa Pulang / Dine-In',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: OwnerColors.onSurfaceVariant,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                formatRupiah(pickup.revenue.round()),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: OwnerColors.tertiary,
                                ),
                              ),
                              Text(
                                '${pickup.orderCount} pesanan diambil',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: OwnerColors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              const Text(
                '*Tren order delivery melonjak saat jam 17:00 - 20:30 WIB (Lapak Rush Hour).',
                style: TextStyle(
                  fontSize: 11.5,
                  fontStyle: FontStyle.italic,
                  color: OwnerColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _paymentMethodRow({
    required Color color,
    required String title,
    required String amount,
    required String subLeft,
    required String subRight,
    required double progress,
  }) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  CircleAvatar(radius: 4.5, backgroundColor: color),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              amount,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text(
              subLeft,
              style: const TextStyle(
                fontSize: 11,
                color: OwnerColors.onSurfaceVariant,
              ),
            ),
            Text(
              subRight,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 6,
            backgroundColor: OwnerColors.surfaceContainerHigh,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }

  Widget _buildTop5MenuCard() {
    final topMenus = _topMenus;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: OwnerColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.local_fire_department_rounded,
                    color: OwnerColors.primary,
                    size: 22,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Top 5 Menu Paling Laris',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Berdasarkan volume penjualan 7 hari terakhir',
                          style: TextStyle(
                            fontSize: 12,
                            color: OwnerColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: OwnerColors.tertiaryFixed,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'High Velocity',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: OwnerColors.onTertiaryFixed,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (topMenus.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Belum ada penjualan menu pada periode ini.',
                style: TextStyle(color: OwnerColors.onSurfaceVariant),
              ),
            ),
          ...topMenus.map((item) {
            final badgeBg = item.rank == 1
                ? OwnerColors.primary
                : item.rank == 2
                ? OwnerColors.secondaryContainer
                : OwnerColors.surfaceContainerHigh;
            final badgeFg = item.rank == 1
                ? OwnerColors.onPrimary
                : item.rank == 2
                ? OwnerColors.onSecondaryContainer
                : OwnerColors.onSurface;

            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 360;
                  final rank = CircleAvatar(
                    radius: 13,
                    backgroundColor: badgeBg,
                    child: Text(
                      '#${item.rank}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: badgeFg,
                      ),
                    ),
                  );
                  final image = Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: OwnerColors.secondaryFixed,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.ramen_dining_rounded,
                      color: OwnerColors.primary,
                      size: 22,
                    ),
                  );
                  final details = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        item.subtitle,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: OwnerColors.onSurfaceVariant,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  );
                  final revenue = Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        item.revenue,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        item.growth,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: item.isPositiveHighlight
                              ? OwnerColors.tertiary
                              : OwnerColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  );

                  return Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: OwnerColors.surfaceContainerLow.withValues(
                        alpha: 0.55,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: compact
                        ? Column(
                            children: [
                              Row(
                                children: [
                                  rank,
                                  const SizedBox(width: 8),
                                  image,
                                  const SizedBox(width: 8),
                                  Expanded(child: details),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Align(
                                alignment: Alignment.centerRight,
                                child: revenue,
                              ),
                            ],
                          )
                        : Row(
                            children: [
                              rank,
                              const SizedBox(width: 10),
                              image,
                              const SizedBox(width: 12),
                              Expanded(child: details),
                              const SizedBox(width: 8),
                              revenue,
                            ],
                          ),
                  );
                },
              ),
            );
          }),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: OwnerColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                const summary = Text(
                  'Ringkasan menu berdasarkan transaksi lunas pada periode aktif.',
                  style: TextStyle(
                    fontSize: 12,
                    color: OwnerColors.onSurfaceVariant,
                  ),
                );
                const action = Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Analisis Lengkap',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: OwnerColors.primary,
                      ),
                    ),
                    SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 15,
                      color: OwnerColors.primary,
                    ),
                  ],
                );
                if (constraints.maxWidth < 420) {
                  return const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      summary,
                      SizedBox(height: 8),
                      Align(alignment: Alignment.centerRight, child: action),
                    ],
                  );
                }
                return const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: summary),
                    action,
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  List<TopMenuItem> _buildTopMenus(List<Map<String, dynamic>> rows) {
    final totals = <String, _MenuTotals>{};
    for (final row in rows) {
      final name = (row['menu_name'] ?? 'Menu').toString();
      final quantity = _asNumber(row['quantity']);
      final subtotal = _asNumber(row['subtotal']);
      final entry = totals.putIfAbsent(name, _MenuTotals.new);
      entry.quantity += quantity;
      entry.revenue += subtotal;
    }
    final sorted = totals.entries.toList()
      ..sort((a, b) => b.value.quantity.compareTo(a.value.quantity));
    return [
      for (var index = 0; index < sorted.length && index < 5; index++)
        TopMenuItem(
          rank: index + 1,
          name: sorted[index].key,
          subtitle: '${sorted[index].value.quantity} porsi terjual',
          revenue: formatRupiah(sorted[index].value.revenue),
          growth: '${sorted[index].value.quantity} porsi',
        ),
    ];
  }

  TransactionRecord _transactionFromOrder(Map<String, dynamic> order) {
    final createdAt =
        DateTime.tryParse((order['created_at'] ?? '').toString())?.toLocal() ??
        DateTime.now();
    final location = order['locations'];
    final locationName = location is Map
        ? (location['name'] ?? 'Gerai').toString()
        : 'Gerai';
    final status = switch ((order['order_status'] ?? '').toString()) {
      'SELESAI' => 'Selesai',
      'DITOLAK' => 'Ditolak',
      'DIANTAR' => 'Diantar',
      'DIPROSES' => 'Diproses',
      _ => 'Menunggu',
    };
    final time =
        '${createdAt.hour.toString().padLeft(2, '0')}:'
        '${createdAt.minute.toString().padLeft(2, '0')} WIB';

    return TransactionRecord(
      id: (order['ticket_code'] ?? '-').toString(),
      terminalInfo: locationName,
      time: time,
      outlet: locationName,
      customer: (order['customer_name'] ?? 'Pelanggan').toString(),
      subCustomer: (order['customer_whatsapp'] ?? '').toString(),
      orderType: (order['order_type'] ?? '').toString() == 'PICKUP'
          ? 'Pickup'
          : 'Delivery',
      paymentMethod: (order['payment_method'] ?? '').toString() == 'QRIS'
          ? 'QRIS'
          : 'Cash',
      total: formatRupiah(_asNumber(order['total_amount'])),
      status: status,
      cashier: '-',
    );
  }

  double _asNumber(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  Widget _buildRecentTransactionsCard() {
    final transactions = _recentTransactions;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: OwnerColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 560;
              final heading = Row(
                children: [
                  const Icon(
                    Icons.history_rounded,
                    color: OwnerColors.primary,
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '5 Transaksi Terkini',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Data masuk secara otomatis dari kasir cabang',
                          style: const TextStyle(
                            fontSize: 12,
                            color: OwnerColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
              final action = TextButton.icon(
                onPressed: widget.onNavigateToTransactions,
                icon: Text(
                  compact
                      ? 'Lihat semua'
                      : 'Lihat Semua Transaksi di Laporan Transaksi',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: OwnerColors.primary,
                  ),
                ),
                label: const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: OwnerColors.primary,
                ),
              );
              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    heading,
                    Align(alignment: Alignment.centerRight, child: action),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: heading),
                  action,
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(
                OwnerColors.surfaceContainerLow,
              ),
              columns: const [
                DataColumn(label: Text('No. Transaksi')),
                DataColumn(label: Text('Waktu & Gerai')),
                DataColumn(label: Text('Pelanggan')),
                DataColumn(label: Text('Jenis Pesanan')),
                DataColumn(label: Text('Metode Bayar')),
                DataColumn(label: Text('Total Pembayaran'), numeric: true),
                DataColumn(label: Text('Status')),
              ],
              rows: transactions.map((trx) {
                return DataRow(
                  cells: [
                    DataCell(
                      Text(
                        trx.id,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: OwnerColors.primary,
                        ),
                      ),
                    ),
                    DataCell(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            trx.time,
                            style: const TextStyle(fontWeight: FontWeight.w500),
                          ),
                          Text(
                            trx.outlet,
                            style: const TextStyle(
                              fontSize: 11,
                              color: OwnerColors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    DataCell(
                      Text(
                        trx.customer,
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ),
                    DataCell(
                      _pillBadge(
                        trx.orderType,
                        OwnerColors.secondaryContainer,
                        OwnerColors.onSecondaryContainer,
                      ),
                    ),
                    DataCell(
                      _pillBadge(
                        trx.paymentMethod,
                        OwnerColors.surfaceContainer,
                        OwnerColors.onSurface,
                      ),
                    ),
                    DataCell(
                      Text(
                        trx.total,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    DataCell(
                      _pillBadge(
                        trx.status,
                        trx.status == 'Selesai'
                            ? OwnerColors.tertiaryFixed
                            : OwnerColors.errorContainer,
                        trx.status == 'Selesai'
                            ? OwnerColors.onTertiaryFixed
                            : OwnerColors.error,
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: OwnerColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.verified_user_rounded,
                  color: OwnerColors.primary,
                  size: 20,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: TextStyle(
                        fontSize: 12,
                        color: OwnerColors.onSurfaceVariant,
                      ),
                      children: [
                        TextSpan(
                          text: 'Mode Owner (Read-Only): ',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: OwnerColors.onSurface,
                          ),
                        ),
                        TextSpan(
                          text: 'Seluruh data disinkronisasi langsung dari sistem POS Kasir dan Web Pelanggan secara terenkripsi. Fitur edit maupun pembatalan transaksi dinonaktifkan pada portal ini untuk menjaga transparansi dan integritas buku pembukuan usaha.',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pillBadge(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}

class _MenuTotals {
  double quantity = 0;
  double revenue = 0;
}
