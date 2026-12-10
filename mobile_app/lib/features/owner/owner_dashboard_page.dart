import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/data/models/owner_sales_models.dart';
import 'package:lapak_jajanan/data/services/supabase_service.dart';

import '../../core/theme/owner_theme.dart';
import '../../data/models/analytics_models.dart';
import 'owner_monitoring_page.dart';
import 'order_type_page.dart';
import 'owner_analytics_page.dart';
import 'payment_method_page.dart';
import 'sales_report_page.dart';
import 'transaction_report_page.dart';
import 'widgets/custom_charts.dart';
import 'widgets/kpi_card.dart';
import 'widgets/owner_shell.dart';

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
      const PaymentMethodPage(),
      const OrderTypePage(),
      const OwnerMonitoringPage(),
      const OwnerAnalyticsPage(),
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

class _OwnerDashboardContentState extends ConsumerState<_OwnerDashboardContent> {
  int _selectedPreset = 1;
  bool _isRefreshing = false;
  SalesDateRange _period = SalesDateRange.lastSevenDays();
  OwnerSalesSummary _summary = const OwnerSalesSummary.empty();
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
      _isRefreshing = true;
      _loadError = null;
    });
    try {
      final orders = await ref.read(supabaseServiceProvider).fetchSalesOrders(
        start: _period.start,
        endExclusive: _period.endExclusive,
      );
      final summary = OwnerSalesSummary.fromOrders(orders, period: _period);
      if (!mounted || requestVersion != _requestVersion) return;
      setState(() {
        _summary = summary;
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
    setState(() {
      _selectedPreset = -1;
      _period = SalesDateRange.custom(selected.start, selected.end);
    });
    unawaited(_loadSales());
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 960;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
                  TextButton(
                    onPressed: _loadSales,
                    child: const Text('Coba lagi'),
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
                KpiMetricCard(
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
                KpiMetricCard(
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
                KpiMetricCard(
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
                KpiMetricCard(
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
              OutlinedButton.icon(
                onPressed: _selectCustomPeriod,
                icon: const Icon(Icons.calendar_month_rounded, size: 15),
                label: Text(_period.label),
              ),
              ElevatedButton.icon(
                onPressed: _isRefreshing ? null : _loadSales,
                style: ElevatedButton.styleFrom(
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
                icon: AnimatedRotation(
                  turns: _isRefreshing ? 1 : 0,
                  duration: const Duration(milliseconds: 500),
                  child: const Icon(Icons.sync_rounded, size: 16),
                ),
                label: const Text(
                  'Refresh',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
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
                          formatTanggalIndonesia(day.date, includeWeekday: true),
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
                    child: const Text(
                      '1.428 Transaksi',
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
                          amount: 'Rp 27,20 Jt',
                          subLeft: '885 transaksi',
                          subRight: '62,0%',
                          progress: 0.62,
                        ),
                        const SizedBox(height: 10),
                        _paymentMethodRow(
                          color: OwnerColors.secondary,
                          title: 'Tunai / Cash Kasir',
                          amount: 'Rp 16,67 Jt',
                          subLeft: '543 transaksi',
                          subRight: '38,0%',
                          progress: 0.38,
                        ),
                      ],
                    );
                    const chart = DonutPaymentChart(
                      primaryPercent: 62,
                      centerTitle: '62%',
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
                    child: const Text(
                      'Total 1.428 Pesanan',
                      style: TextStyle(
                        fontSize: 11,
                        color: OwnerColors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Wrap(
                spacing: 12,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    'Delivery Online (58%)',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'Pickup Mandiri (42%)',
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
                        flex: 58,
                        child: Container(
                          color: OwnerColors.primary,
                          alignment: Alignment.center,
                          child: const Text(
                            '58%',
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 42,
                        child: Container(
                          color: OwnerColors.tertiary,
                          alignment: Alignment.center,
                          child: const Text(
                            '42%',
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
                          child: const Column(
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
                                'Rp 25.447.500',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: OwnerColors.primary,
                                ),
                              ),
                              Text(
                                '828 pesanan selesai',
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
                          child: const Column(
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
                                'Rp 18.427.500',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: OwnerColors.tertiary,
                                ),
                              ),
                              Text(
                                '600 pesanan diambil',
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
          ...MockAnalyticsRepository.topMenus.map((item) {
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
                  '5 Menu ini menyumbang 88.2% omset makanan total',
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

  Widget _buildRecentTransactionsCard() {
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
              rows: MockAnalyticsRepository.transactions.map((trx) {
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
