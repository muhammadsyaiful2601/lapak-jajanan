import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/owner_theme.dart';
import 'models/owner_monitoring_model.dart';

enum _MonitoringTableView { daily, audit }

class OwnerMonitoringPage extends StatefulWidget {
  const OwnerMonitoringPage({super.key});

  @override
  State<OwnerMonitoringPage> createState() => _OwnerMonitoringPageState();
}

class _OwnerMonitoringPageState extends State<OwnerMonitoringPage> {
  OwnerMonitoringPeriod _period = OwnerMonitoringPeriod.last7Days;
  OwnerMonitoringOutlet _outlet = OwnerMonitoringOutlet.all;
  String _orderType = 'Semua Jenis';
  _MonitoringTableView _tableView = _MonitoringTableView.audit;
  String? _selectedTransactionId;
  int? _selectedDayIndex;
  bool _isRefreshing = false;
  final TextEditingController _searchController = TextEditingController();

  static const _orderTypes = [
    'Semua Jenis',
    'Online Delivery',
    'Online Pickup',
    'Dine-in POS',
    'Walk-in POS',
  ];

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _period = OwnerMonitoringPeriod.last7Days;
      _outlet = OwnerMonitoringOutlet.all;
      _orderType = _orderTypes.first;
      _searchQuery = '';
    });
  }

  void _refreshData() {
    setState(() => _isRefreshing = true);
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      if (mounted) setState(() => _isRefreshing = false);
    });
  }

  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dailyMetrics = OwnerMonitoringRepository.filterDailyMetrics(
      period: _period,
      outlet: _outlet,
    );
    final allTransactions =
        OwnerMonitoringRepository.filterDeliveryCostAuditItems(
          period: _period,
          outlet: _outlet,
        );
    final transactions = allTransactions
        .where(
          (item) => _orderType == 'Semua Jenis' || item.orderType == _orderType,
        )
        .where(_matchesSearch)
        .toList();
    final completedTransactions = transactions
        .where((item) => item.isCompleted)
        .toList();
    final deliveries = completedTransactions
        .where((item) => item.isDelivery)
        .toList();
    final onlineOrders = completedTransactions
        .where((item) => item.isOnline)
        .length;
    final posOrders = completedTransactions.where((item) => item.isPos).length;
    final totalTransactions = dailyMetrics.fold<int>(
      0,
      (total, metric) => total + metric.transactionCount,
    );
    final grossSales = dailyMetrics.fold<int>(
      0,
      (total, metric) => total + metric.grossSales,
    );
    final netRevenue = dailyMetrics.fold<int>(
      0,
      (total, metric) => total + metric.netRevenue,
    );
    final itemsSold = dailyMetrics.fold<int>(
      0,
      (total, metric) => total + metric.itemsSold,
    );
    final averageOrderValue = totalTransactions == 0
        ? 0
        : (grossSales / totalTransactions).round();
    final averageKitchenMinutes = _weightedAverage(
      dailyMetrics.map(
        (metric) => (
          value: metric.averageKitchenProcessingMinutes,
          weight: metric.transactionCount,
        ),
      ),
    );
    final averageSla = _weightedAverage(
      dailyMetrics.map(
        (metric) =>
            (value: metric.onTimeSlaPercent, weight: metric.transactionCount),
      ),
    );
    final totalDeliveryFees = deliveries.fold<int>(
      0,
      (total, item) => total + item.deliveryFeeCharged,
    );
    final averageDeliveryFee = deliveries.isEmpty
        ? 0
        : (totalDeliveryFees / deliveries.length).round();
    final onlineVsPosTotal = onlineOrders + posOrders;
    final onlinePercent = onlineVsPosTotal == 0
        ? 0.0
        : onlineOrders / onlineVsPosTotal * 100;
    final posPercent = onlineVsPosTotal == 0
        ? 0.0
        : posOrders / onlineVsPosTotal * 100;
    final dailyTarget = _outlet == OwnerMonitoringOutlet.all
        ? 7000000
        : 3500000;
    final activeDeliveryCount = transactions
        .where(
          (item) =>
              item.isDelivery &&
              item.status != 'Selesai' &&
              item.status != 'Dibatalkan',
        )
        .length;
    final completedDeliveryCount = transactions
        .where((item) => item.isDelivery && item.isCompleted)
        .length;
    final trend = _buildTrendPoints(dailyMetrics, dailyTarget);
    final targetSales = trend.length * dailyTarget;
    final targetProgress = targetSales == 0
        ? 0.0
        : (grossSales / targetSales).clamp(0.0, 1.0);
    final selectedTransaction = _selectedTransaction(transactions);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(),
        const SizedBox(height: 18),
        _buildFilters(),
        const SizedBox(height: 18),
        _buildMetricGrid(
          grossSales: grossSales,
          netRevenue: netRevenue,
          targetProgress: targetProgress,
          targetSales: targetSales,
          totalTransactions: totalTransactions,
          averageOrderValue: averageOrderValue,
          itemsSold: itemsSold,
          averageKitchenMinutes: averageKitchenMinutes,
          averageSla: averageSla,
          deliveryFees: totalDeliveryFees,
          completedDeliveryCount: completedDeliveryCount,
          activeDeliveryCount: activeDeliveryCount,
          averageDeliveryFee: averageDeliveryFee,
          onlinePercent: onlinePercent,
          posPercent: posPercent,
        ),
        const SizedBox(height: 18),
        _buildTrendSection(trend),
        const SizedBox(height: 18),
        _buildTransactionsSection(
          dailyMetrics: dailyMetrics,
          transactions: transactions,
          selectedTransaction: selectedTransaction,
        ),
      ],
    );
  }

  Widget _buildHeader() {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      runSpacing: 14,
      spacing: 16,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _Badge(
                  label: 'LAPORAN FINANSIAL & OPERASIONAL',
                  background: OwnerColors.secondaryContainer,
                  foreground: OwnerColors.onSecondaryContainer,
                ),
                _Badge(
                  label: 'Live Sync Data',
                  icon: Icons.circle,
                  background: OwnerColors.tertiaryFixed,
                  foreground: OwnerColors.onTertiaryFixedVariant,
                ),
                _Badge(
                  label: 'Mode Pemilik (Read-Only Analitik)',
                  icon: Icons.lock_outline_rounded,
                  background: OwnerColors.surfaceContainerHigh,
                  foreground: OwnerColors.onSurfaceVariant,
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Monitoring Performa Operasional & Biaya Pengantaran',
              style: TextStyle(
                fontSize: 25,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: OwnerColors.onSurface,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 5),
            const Text(
              'Pantau efisiensi layanan, pencapaian penjualan, dan rekonsiliasi ongkir seluruh gerai.',
              style: TextStyle(
                fontSize: 13,
                color: OwnerColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        OutlinedButton.icon(
          onPressed: _isRefreshing ? null : _refreshData,
          icon: _isRefreshing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh_rounded, size: 18),
          label: Text(_isRefreshing ? 'Menyegarkan...' : 'Segarkan Data'),
          style: OutlinedButton.styleFrom(
            foregroundColor: OwnerColors.primary,
            side: const BorderSide(color: OwnerColors.outlineVariant),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFilters() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: OwnerColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: OwnerColors.surfaceContainerHigh),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const _FilterCaption(
                icon: Icons.calendar_month_outlined,
                label: 'Periode',
              ),
              for (final period in OwnerMonitoringPeriod.values)
                ChoiceChip(
                  label: Text(period.label),
                  selected: _period == period,
                  onSelected: (_) => setState(() => _period = period),
                  selectedColor: OwnerColors.primary,
                  labelStyle: TextStyle(
                    color: _period == period
                        ? OwnerColors.onPrimary
                        : OwnerColors.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  side: BorderSide.none,
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _FilterDropdown<OwnerMonitoringOutlet>(
                label: 'Gerai',
                value: _outlet,
                items: OwnerMonitoringOutlet.values,
                itemLabel: (outlet) => outlet.label,
                onChanged: (value) {
                  if (value != null) setState(() => _outlet = value);
                },
              ),
              _FilterDropdown<String>(
                label: 'Jenis Pesanan',
                value: _orderType,
                items: _orderTypes,
                itemLabel: (type) => type,
                onChanged: (value) {
                  if (value != null) setState(() => _orderType = value);
                },
              ),
              TextButton.icon(
                onPressed: _resetFilters,
                icon: const Icon(Icons.restart_alt_rounded, size: 18),
                label: const Text('Reset Filter'),
                style: TextButton.styleFrom(
                  foregroundColor: OwnerColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Filter jenis pesanan diterapkan pada buku transaksi dan metrik pengantaran; penjualan harian tetap berupa agregat semua jenis.',
            style: TextStyle(fontSize: 11, color: OwnerColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricGrid({
    required int grossSales,
    required int netRevenue,
    required double targetProgress,
    required int targetSales,
    required int totalTransactions,
    required int averageOrderValue,
    required int itemsSold,
    required double averageKitchenMinutes,
    required double averageSla,
    required int deliveryFees,
    required int completedDeliveryCount,
    required int activeDeliveryCount,
    required int averageDeliveryFee,
    required double onlinePercent,
    required double posPercent,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1040
            ? 4
            : constraints.maxWidth >= 640
            ? 2
            : 1;
        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 14,
          mainAxisSpacing: 14,
          mainAxisExtent: 280,
          children: [
            _MetricCard(
              title: 'Total Penjualan (Gross)',
              icon: Icons.payments_outlined,
              value: _formatCurrency(grossSales),
              badge: '+14.2%',
              subtext: 'vs periode sebelumnya',
              footer: 'Target: ${_formatCurrency(targetSales)}',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: targetProgress,
                      minHeight: 8,
                      backgroundColor: OwnerColors.surfaceContainerHigh,
                      valueColor: const AlwaysStoppedAnimation(
                        OwnerColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${(targetProgress * 100).toStringAsFixed(1)}% target tercapai',
                    style: const TextStyle(
                      fontSize: 11,
                      color: OwnerColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            _MetricCard(
              title: 'Pendapatan Bersih (Net)',
              icon: Icons.account_balance_wallet_outlined,
              iconColor: OwnerColors.tertiary,
              value: _formatCurrency(netRevenue),
              badge: 'PB1 10%',
              subtext: 'setelah pajak & promo',
              footer: 'Net = gross − PB1 − diskon',
            ),
            _MetricCard(
              title: 'Performa Operasional & Nota',
              icon: Icons.restaurant_outlined,
              value: _formatCount(totalTransactions),
              badge: 'NOTA',
              subtext: 'total transaksi',
              footer: 'AOV ${_formatCurrency(averageOrderValue)}',
              child: Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Wrap(
                  spacing: 14,
                  runSpacing: 4,
                  children: [
                    _InlineMetric(
                      label: 'Porsi',
                      value: _formatCount(itemsSold),
                    ),
                    _InlineMetric(
                      label: 'Dapur',
                      value: '${averageKitchenMinutes.toStringAsFixed(1)} mnt',
                    ),
                    _InlineMetric(
                      label: 'SLA tepat waktu',
                      value: '${averageSla.toStringAsFixed(1)}%',
                    ),
                  ],
                ),
              ),
            ),
            _MetricCard(
              title: 'Biaya Pengantaran (Delivery)',
              icon: Icons.delivery_dining_outlined,
              value: _formatCurrency(deliveryFees),
              badge: '$completedDeliveryCount selesai',
              subtext: '$activeDeliveryCount order aktif',
              footer:
                  'Rata-rata ${_formatCurrency(averageDeliveryFee)} / antar',
              child: Padding(
                padding: const EdgeInsets.only(top: 5),
                child: _RatioBar(
                  onlinePercent: onlinePercent,
                  posPercent: posPercent,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildTrendSection(List<_TrendPoint> points) {
    final weekdays = points.where((point) => point.date.weekday < 6).toList();
    final weekends = points.where((point) => point.date.weekday >= 6).toList();
    final weekdayAverage = _average(weekdays.map((point) => point.grossSales));
    final weekendAverage = _average(weekends.map((point) => point.grossSales));
    final maxAverage = math.max(weekdayAverage, weekendAverage);

    return _SectionCard(
      title: 'Tren Penjualan Kotor vs Pendapatan Bersih',
      subtitle: 'Perbandingan penjualan harian dengan target serta rata-rata performa weekday dan weekend.',
      trailing: const Wrap(
        spacing: 12,
        runSpacing: 6,
        children: [
          _LegendItem(color: OwnerColors.primary, label: 'Penjualan Kotor'),
          _LegendItem(color: OwnerColors.tertiary, label: 'Pendapatan Bersih'),
          _LegendItem(
            color: OwnerColors.outline,
            label: 'Target Harian',
            dashed: true,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _InteractiveSalesChart(
            data: points,
            selectedIndex: _selectedDayIndex,
            onSelect: (index) {
              if (_selectedDayIndex != index) {
                setState(() => _selectedDayIndex = index);
              }
            },
          ),
          const SizedBox(height: 12),
          Text(
            'Rata-rata penjualan kotor per hari',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: OwnerColors.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _AverageComparison(
                  label: 'Weekday',
                  average: weekdayAverage,
                  maxAverage: maxAverage,
                  color: OwnerColors.primary,
                  days: weekdays.length,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _AverageComparison(
                  label: 'Weekend',
                  average: weekendAverage,
                  maxAverage: maxAverage,
                  color: OwnerColors.tertiary,
                  days: weekends.length,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionsSection({
    required List<DailyOperationalMetric> dailyMetrics,
    required List<DeliveryCostAuditItem> transactions,
    required DeliveryCostAuditItem? selectedTransaction,
  }) {
    return _SectionCard(
      title: 'Rincian Operasional & Audit Biaya Pengantaran',
      subtitle: 'Buku transaksi dan rekonsiliasi ongkir dalam mode pemilik read-only.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _SectionTab(
                label: 'Rincian Harian',
                icon: Icons.view_day_outlined,
                selected: _tableView == _MonitoringTableView.daily,
                onTap: () =>
                    setState(() => _tableView = _MonitoringTableView.daily),
              ),
              _SectionTab(
                label: 'Buku Transaksi & Audit Ongkir',
                icon: Icons.receipt_long_outlined,
                selected: _tableView == _MonitoringTableView.audit,
                onTap: () =>
                    setState(() => _tableView = _MonitoringTableView.audit),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_tableView == _MonitoringTableView.daily)
            _buildDailyTable(dailyMetrics)
          else ...[
            _buildTransactionSearch(),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final showSideDetail = constraints.maxWidth >= 1000;
                final table = _buildAuditTable(
                  context,
                  transactions,
                  selectedTransaction?.transactionId,
                  showSideDetail: showSideDetail,
                );
                if (!showSideDetail) return table;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 7, child: table),
                    const SizedBox(width: 14),
                    Expanded(
                      flex: 4,
                      child: selectedTransaction == null
                          ? const _EmptyDetail()
                          : _AuditDetailCard(item: selectedTransaction),
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTransactionSearch() {
    return SizedBox(
      width: 360,
      child: TextField(
        key: const Key('owner-monitoring-transaction-search'),
        controller: _searchController,
        onChanged: (value) => setState(() => _searchQuery = value),
        decoration: InputDecoration(
          labelText: 'Cari Transaksi',
          hintText: 'ID, pelanggan, gerai, atau kurir',
          prefixIcon: const Icon(Icons.search_rounded, size: 19),
          suffixIcon: _searchQuery.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Hapus pencarian',
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
          filled: true,
          fillColor: OwnerColors.surfaceContainerLow,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  bool _matchesSearch(DeliveryCostAuditItem item) {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return true;
    return [
      item.transactionId,
      item.customerName,
      item.outlet,
      item.deliveryService,
      item.orderType,
      item.paymentMethod,
    ].any((value) => value.toLowerCase().contains(query));
  }

  Widget _buildDailyTable(List<DailyOperationalMetric> metrics) {
    if (metrics.isEmpty) {
      return const _EmptyTable(label: 'Tidak ada data harian.');
    }
    return _ScrollableTable(
      child: DataTable(
        headingRowColor: const WidgetStatePropertyAll(
          OwnerColors.surfaceContainerLow,
        ),
        columns: const [
          DataColumn(label: Text('Tanggal')),
          DataColumn(label: Text('Gerai')),
          DataColumn(label: Text('Nota'), numeric: true),
          DataColumn(label: Text('Porsi / Item'), numeric: true),
          DataColumn(label: Text('AOV'), numeric: true),
          DataColumn(label: Text('Gross'), numeric: true),
          DataColumn(label: Text('Net'), numeric: true),
          DataColumn(label: Text('Dapur'), numeric: true),
          DataColumn(label: Text('SLA'), numeric: true),
        ],
        rows: [
          for (final metric in metrics)
            DataRow(
              cells: [
                DataCell(Text(metric.dayLabel)),
                DataCell(Text(metric.outlet)),
                DataCell(Text(_formatCount(metric.transactionCount))),
                DataCell(Text(_formatCount(metric.itemsSold))),
                DataCell(Text(_formatCurrency(metric.averageOrderValue))),
                DataCell(Text(_formatCurrency(metric.grossSales))),
                DataCell(Text(_formatCurrency(metric.netRevenue))),
                DataCell(
                  Text(
                    '${metric.averageKitchenProcessingMinutes.toStringAsFixed(1)} mnt',
                  ),
                ),
                DataCell(
                  Text('${metric.onTimeSlaPercent.toStringAsFixed(1)}%'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildAuditTable(
    BuildContext context,
    List<DeliveryCostAuditItem> transactions,
    String? selectedId, {
    required bool showSideDetail,
  }) {
    if (transactions.isEmpty) {
      return const _EmptyTable(label: 'Tidak ada transaksi untuk filter ini.');
    }

    return _ScrollableTable(
      maxHeight: showSideDetail ? 650 : null,
      child: DataTable(
        showCheckboxColumn: false,
        headingRowColor: const WidgetStatePropertyAll(
          OwnerColors.surfaceContainerLow,
        ),
        dataRowMinHeight: 58,
        dataRowMaxHeight: 72,
        columns: const [
          DataColumn(label: Text('Tanggal / Waktu')),
          DataColumn(label: Text('No. Transaksi')),
          DataColumn(label: Text('Gerai')),
          DataColumn(label: Text('Pelanggan / Kurir')),
          DataColumn(label: Text('Jenis Pesanan')),
          DataColumn(label: Text('Ongkir'), numeric: true),
          DataColumn(label: Text('Metode Bayar')),
          DataColumn(label: Text('Total'), numeric: true),
          DataColumn(label: Text('Status Audit')),
        ],
        rows: [
          for (final item in transactions)
            DataRow(
              selected: item.transactionId == selectedId,
              onSelectChanged: (_) => _openTransaction(
                context,
                item,
                showSideDetail: showSideDetail,
              ),
              cells: [
                DataCell(
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_formatDate(item.transactionTime)),
                      Text(
                        _formatTime(item.transactionTime),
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
                    item.transactionId,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: OwnerColors.primary,
                    ),
                  ),
                ),
                DataCell(Text(item.outlet)),
                DataCell(
                  SizedBox(
                    width: 150,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.customerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          item.deliveryService,
                          style: const TextStyle(
                            fontSize: 11,
                            color: OwnerColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                DataCell(Text(item.orderType)),
                DataCell(Text(_formatCurrency(item.deliveryFeeCharged))),
                DataCell(Text(item.paymentMethod)),
                DataCell(Text(_formatCurrency(item.totalPayment))),
                DataCell(_AuditStatus(status: item.status)),
              ],
            ),
        ],
      ),
    );
  }

  void _openTransaction(
    BuildContext context,
    DeliveryCostAuditItem item, {
    required bool showSideDetail,
  }) {
    if (showSideDetail) {
      setState(() => _selectedTransactionId = item.transactionId);
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: OwnerColors.surface,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.88,
          child: _AuditDetailCard(item: item),
        ),
      ),
    );
  }

  DeliveryCostAuditItem? _selectedTransaction(
    List<DeliveryCostAuditItem> transactions,
  ) {
    for (final item in transactions) {
      if (item.transactionId == _selectedTransactionId) return item;
    }
    return transactions.isEmpty ? null : transactions.first;
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;

  const _Badge({
    required this.label,
    required this.background,
    required this.foreground,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: foreground),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              softWrap: true,
              style: TextStyle(
                color: foreground,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterCaption extends StatelessWidget {
  final IconData icon;
  final String label;

  const _FilterCaption({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: OwnerColors.onSurfaceVariant),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: OwnerColors.onSurface,
          ),
        ),
      ],
    );
  }
}

class _FilterDropdown<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<T> items;
  final String Function(T) itemLabel;
  final ValueChanged<T?> onChanged;

  const _FilterDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.itemLabel,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 220,
      child: DropdownButtonFormField<T>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: OwnerColors.surfaceContainerLow,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 9,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: BorderSide.none,
          ),
        ),
        items: [
          for (final item in items)
            DropdownMenuItem<T>(value: item, child: Text(itemLabel(item))),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color iconColor;
  final String value;
  final String badge;
  final String subtext;
  final String footer;
  final Widget? child;

  const _MetricCard({
    required this.title,
    required this.icon,
    this.iconColor = OwnerColors.primary,
    required this.value,
    required this.badge,
    required this.subtext,
    required this.footer,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: OwnerColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: OwnerColors.surfaceContainerHigh),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2C1E16).withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: OwnerColors.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(icon, size: 19, color: iconColor),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 25,
              fontWeight: FontWeight.w800,
              color: OwnerColors.onSurface,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 7),
          Wrap(
            spacing: 7,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Badge(
                label: badge,
                background: OwnerColors.tertiaryFixed.withValues(alpha: 0.6),
                foreground: OwnerColors.onTertiaryFixedVariant,
              ),
              Text(
                subtext,
                style: const TextStyle(
                  fontSize: 11,
                  color: OwnerColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const Spacer(),
          Text(
            footer,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: OwnerColors.onSurfaceVariant,
            ),
          ),
          ?child,
        ],
      ),
    );
  }
}

class _InlineMetric extends StatelessWidget {
  final String label;
  final String value;

  const _InlineMetric({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        style: const TextStyle(
          fontSize: 11,
          color: OwnerColors.onSurfaceVariant,
        ),
        children: [
          TextSpan(text: '$label '),
          TextSpan(
            text: value,
            style: const TextStyle(
              color: OwnerColors.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _RatioBar extends StatelessWidget {
  final double onlinePercent;
  final double posPercent;

  const _RatioBar({required this.onlinePercent, required this.posPercent});

  @override
  Widget build(BuildContext context) {
    final hasVolume = onlinePercent + posPercent > 0;
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: hasVolume
              ? Row(
                  children: [
                    if (onlinePercent > 0)
                      Expanded(
                        flex: onlinePercent.round().clamp(1, 100),
                        child: Container(height: 6, color: OwnerColors.primary),
                      ),
                    if (posPercent > 0)
                      Expanded(
                        flex: posPercent.round().clamp(1, 100),
                        child: Container(
                          height: 6,
                          color: OwnerColors.tertiary,
                        ),
                      ),
                  ],
                )
              : Container(height: 6, color: OwnerColors.surfaceContainerHigh),
        ),
        const SizedBox(height: 5),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          runSpacing: 4,
          children: [
            Text(
              'Online ${onlinePercent.toStringAsFixed(0)}%',
              style: const TextStyle(
                fontSize: 10,
                color: OwnerColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              'POS ${posPercent.toStringAsFixed(0)}%',
              style: const TextStyle(
                fontSize: 10,
                color: OwnerColors.tertiary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget? trailing;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.subtitle,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: OwnerColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: OwnerColors.surfaceContainerHigh),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            runSpacing: 8,
            spacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: OwnerColors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: OwnerColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  final bool dashed;

  const _LegendItem({
    required this.color,
    required this.label,
    this.dashed = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 18,
          height: 10,
          child: CustomPaint(
            painter: _LegendLinePainter(color: color, dashed: dashed),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10.5,
            color: OwnerColors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _LegendLinePainter extends CustomPainter {
  final Color color;
  final bool dashed;

  const _LegendLinePainter({required this.color, required this.dashed});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    if (dashed) {
      for (var start = 0.0; start < size.width; start += 6) {
        canvas.drawLine(
          Offset(start, size.height / 2),
          Offset(math.min(start + 3, size.width), size.height / 2),
          paint,
        );
      }
    } else {
      canvas.drawLine(
        Offset(0, size.height / 2),
        Offset(size.width, size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LegendLinePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.dashed != dashed;
}

class _TrendPoint {
  final DateTime date;
  final String label;
  final int grossSales;
  final int netRevenue;
  final int target;

  const _TrendPoint({
    required this.date,
    required this.label,
    required this.grossSales,
    required this.netRevenue,
    required this.target,
  });
}

List<_TrendPoint> _buildTrendPoints(
  List<DailyOperationalMetric> metrics,
  int dailyTarget,
) {
  final grouped = <DateTime, List<DailyOperationalMetric>>{};
  for (final metric in metrics) {
    final date = DateTime(metric.date.year, metric.date.month, metric.date.day);
    grouped.putIfAbsent(date, () => []).add(metric);
  }
  return grouped.entries.map((entry) {
    final rows = entry.value;
    final gross = rows.fold<int>(0, (total, row) => total + row.grossSales);
    final net = rows.fold<int>(0, (total, row) => total + row.netRevenue);
    return _TrendPoint(
      date: entry.key,
      label: rows.first.dayLabel,
      grossSales: gross,
      netRevenue: net,
      target: dailyTarget,
    );
  }).toList()..sort((a, b) => a.date.compareTo(b.date));
}

class _InteractiveSalesChart extends StatefulWidget {
  final List<_TrendPoint> data;
  final int? selectedIndex;
  final ValueChanged<int> onSelect;

  const _InteractiveSalesChart({
    required this.data,
    required this.selectedIndex,
    required this.onSelect,
  });

  @override
  State<_InteractiveSalesChart> createState() => _InteractiveSalesChartState();
}

class _InteractiveSalesChartState extends State<_InteractiveSalesChart> {
  void _selectAt(Offset position, double width) {
    if (widget.data.isEmpty) return;
    const leftInset = 54.0;
    const rightInset = 18.0;
    final plotWidth = width - leftInset - rightInset;
    final fraction = ((position.dx - leftInset) / plotWidth).clamp(0.0, 1.0);
    final index = (fraction * (widget.data.length - 1)).round();
    widget.onSelect(index);
  }

  @override
  Widget build(BuildContext context) {
    final selectedIndex =
        widget.selectedIndex != null &&
            widget.selectedIndex! < widget.data.length
        ? widget.selectedIndex!
        : (widget.data.isEmpty ? null : widget.data.length - 1);
    final selected = selectedIndex == null ? null : widget.data[selectedIndex];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (selected != null)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: OwnerColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  selected.label,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                _TooltipValue(
                  color: OwnerColors.primary,
                  label: 'Gross ${_formatCurrency(selected.grossSales)}',
                ),
                _TooltipValue(
                  color: OwnerColors.tertiary,
                  label: 'Net ${_formatCurrency(selected.netRevenue)}',
                ),
                _TooltipValue(
                  color: OwnerColors.outline,
                  label: 'Target ${_formatCurrency(selected.target)}',
                ),
              ],
            ),
          ),
        SizedBox(
          height: 285,
          width: double.infinity,
          child: LayoutBuilder(
            builder: (context, constraints) => MouseRegion(
              onHover: (event) =>
                  _selectAt(event.localPosition, constraints.maxWidth),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (details) =>
                    _selectAt(details.localPosition, constraints.maxWidth),
                child: CustomPaint(
                  painter: _SalesChartPainter(
                    data: widget.data,
                    selectedIndex: selectedIndex,
                  ),
                  size: Size(constraints.maxWidth, 285),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TooltipValue extends StatelessWidget {
  final Color color;
  final String label;

  const _TooltipValue({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(radius: 3, backgroundColor: color),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}

class _SalesChartPainter extends CustomPainter {
  final List<_TrendPoint> data;
  final int? selectedIndex;

  const _SalesChartPainter({required this.data, required this.selectedIndex});

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty || size.width <= 80 || size.height <= 50) return;
    const left = 54.0;
    const right = 18.0;
    const top = 14.0;
    const bottom = 32.0;
    final plot = Rect.fromLTRB(
      left,
      top,
      size.width - right,
      size.height - bottom,
    );
    final maxValue = data
        .map(
          (point) => math.max(
            point.grossSales,
            math.max(point.netRevenue, point.target),
          ),
        )
        .reduce(math.max)
        .toDouble();
    final scaleMax = maxValue == 0 ? 1.0 : maxValue * 1.15;

    for (var tick = 0; tick <= 4; tick++) {
      final y = plot.bottom - plot.height * tick / 4;
      canvas.drawLine(
        Offset(plot.left, y),
        Offset(plot.right, y),
        Paint()
          ..color = OwnerColors.surfaceContainerHigh
          ..strokeWidth = 1,
      );
      _drawText(
        canvas,
        _formatCompactCurrency((scaleMax * tick / 4).round()),
        Offset(0, y - 7),
        color: OwnerColors.onSurfaceVariant,
        fontSize: 9,
      );
    }

    Offset pointOffset(int index, int value) {
      final x = data.length == 1
          ? plot.center.dx
          : plot.left + plot.width * index / (data.length - 1);
      final y = plot.bottom - (value / scaleMax) * plot.height;
      return Offset(x, y);
    }

    Path linePath(int Function(_TrendPoint) valueFor) {
      final path = Path();
      for (var index = 0; index < data.length; index++) {
        final point = pointOffset(index, valueFor(data[index]));
        if (index == 0) {
          path.moveTo(point.dx, point.dy);
        } else {
          path.lineTo(point.dx, point.dy);
        }
      }
      return path;
    }

    Path areaPath(int Function(_TrendPoint) valueFor) {
      final path = linePath(valueFor);
      final last = pointOffset(data.length - 1, valueFor(data.last));
      final first = pointOffset(0, valueFor(data.first));
      path
        ..lineTo(last.dx, plot.bottom)
        ..lineTo(first.dx, plot.bottom)
        ..close();
      return path;
    }

    final grossPath = linePath((point) => point.grossSales);
    final netPath = linePath((point) => point.netRevenue);
    canvas.drawPath(
      areaPath((point) => point.grossSales),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x4494452C), Color(0x0394452C)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(plot)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      areaPath((point) => point.netRevenue),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x443E6447), Color(0x033E6447)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(plot)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      grossPath,
      Paint()
        ..color = OwnerColors.primary
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      netPath,
      Paint()
        ..color = OwnerColors.tertiary
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    final targetPath = linePath((point) => point.target);
    final targetMetrics = targetPath.computeMetrics();
    for (final metric in targetMetrics) {
      for (double distance = 0; distance < metric.length; distance += 9) {
        final end = math.min(distance + 5, metric.length);
        canvas.drawPath(
          metric.extractPath(distance, end),
          Paint()
            ..color = OwnerColors.outline
            ..strokeWidth = 1.5
            ..style = PaintingStyle.stroke,
        );
      }
    }

    for (var index = 0; index < data.length; index++) {
      final gross = pointOffset(index, data[index].grossSales);
      final net = pointOffset(index, data[index].netRevenue);
      final isSelected = index == selectedIndex;
      canvas.drawCircle(
        gross,
        isSelected ? 5 : 3,
        Paint()..color = OwnerColors.primary,
      );
      canvas.drawCircle(
        net,
        isSelected ? 5 : 3,
        Paint()..color = OwnerColors.tertiary,
      );
      final interval = math.max(1, (data.length / 6).ceil());
      if (index % interval == 0 || index == data.length - 1) {
        final label = data[index].date.day.toString();
        _drawText(
          canvas,
          label,
          Offset(gross.dx - 5, plot.bottom + 8),
          color: OwnerColors.onSurfaceVariant,
          fontSize: 9,
        );
      }
    }
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset offset, {
    required Color color,
    required double fontSize,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _SalesChartPainter oldDelegate) =>
      oldDelegate.data != data || oldDelegate.selectedIndex != selectedIndex;
}

class _AverageComparison extends StatelessWidget {
  final String label;
  final double average;
  final double maxAverage;
  final Color color;
  final int days;

  const _AverageComparison({
    required this.label,
    required this.average,
    required this.maxAverage,
    required this.color,
    required this.days,
  });

  @override
  Widget build(BuildContext context) {
    final progress = maxAverage == 0 ? 0.0 : average / maxAverage;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: OwnerColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            runSpacing: 4,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '$days hari',
                style: const TextStyle(
                  fontSize: 10,
                  color: OwnerColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 7,
              backgroundColor: OwnerColors.surfaceContainerHigh,
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${_formatCurrency(average.round())} / hari',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _SectionTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      avatar: Icon(
        icon,
        size: 16,
        color: selected ? OwnerColors.onPrimary : OwnerColors.onSurfaceVariant,
      ),
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: OwnerColors.primary,
      labelStyle: TextStyle(
        color: selected ? OwnerColors.onPrimary : OwnerColors.onSurfaceVariant,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      side: BorderSide.none,
    );
  }
}

class _ScrollableTable extends StatelessWidget {
  final Widget child;
  final double? maxHeight;

  const _ScrollableTable({required this.child, this.maxHeight});

  @override
  Widget build(BuildContext context) {
    final table = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: child,
    );
    final verticallyScrollable = SingleChildScrollView(
      scrollDirection: Axis.vertical,
      child: table,
    );
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border.all(color: OwnerColors.surfaceContainerHigh),
        borderRadius: BorderRadius.circular(12),
      ),
      child: maxHeight == null
          ? verticallyScrollable
          : ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight!),
              child: verticallyScrollable,
            ),
    );
  }
}

class _AuditStatus extends StatelessWidget {
  final String status;

  const _AuditStatus({required this.status});

  @override
  Widget build(BuildContext context) {
    final isCancelled = status == 'Dibatalkan';
    final label = isCancelled
        ? 'Dibatalkan'
        : status == 'Selesai'
        ? 'Selesai Rekonsiliasi'
        : 'Berjalan Real-time';
    final foreground = isCancelled
        ? OwnerColors.error
        : status == 'Selesai'
        ? OwnerColors.tertiary
        : OwnerColors.primary;
    final background = isCancelled
        ? OwnerColors.errorContainer
        : status == 'Selesai'
        ? OwnerColors.tertiaryFixed
        : OwnerColors.secondaryContainer;
    return _Badge(label: label, background: background, foreground: foreground);
  }
}

class _AuditDetailCard extends StatelessWidget {
  final DeliveryCostAuditItem item;

  const _AuditDetailCard({required this.item});

  @override
  Widget build(BuildContext context) {
    final subtotal = item.subtotalMenu;
    final pb1 = item.pb1Tax;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: OwnerColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: OwnerColors.surfaceContainerHigh),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(
                  child: Text(
                    'Detail Audit Transaksi',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: OwnerColors.onSurface,
                    ),
                  ),
                ),
                _Badge(
                  label: 'READ-ONLY',
                  icon: Icons.lock_outline_rounded,
                  background: OwnerColors.surfaceContainerHigh,
                  foreground: OwnerColors.onSurfaceVariant,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              item.transactionId,
              style: const TextStyle(
                color: OwnerColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 14),
            _DetailGroup(
              title: 'Metadata Transaksi',
              rows: [
                ('Waktu', _formatDateTime(item.transactionTime)),
                ('Gerai', item.outlet),
                ('Pelanggan', item.customerName),
                ('Kasir Pelaksana', item.cashierName),
                ('Jenis Pesanan', item.orderType),
                ('Status', item.status),
              ],
            ),
            const SizedBox(height: 12),
            _DetailGroup(
              title: 'Pengantaran & Pembayaran',
              rows: [
                ('Kurir / Layanan', item.deliveryService),
                (
                  'Jarak Pengantaran',
                  item.isDelivery
                      ? '${item.deliveryDistanceKm.toStringAsFixed(1)} km'
                      : '-',
                ),
                ('Metode Bayar', item.paymentMethod),
                ('Referensi Gateway', item.gatewayReference ?? 'Tidak ada'),
              ],
            ),
            const SizedBox(height: 12),
            Text('Item Menu & Catatan', style: _detailHeadingStyle),
            const SizedBox(height: 7),
            for (final menuItem in item.menuItems)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: OwnerColors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${menuItem.quantity}x ${menuItem.name}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          _formatCurrency(
                            menuItem.quantity * menuItem.unitPrice,
                          ),
                          style: const TextStyle(fontSize: 11),
                        ),
                      ],
                    ),
                    for (final note in menuItem.specialNotes)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          '• $note',
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: OwnerColors.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (item.specialNotes.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                'Catatan: ${item.specialNotes}',
                style: const TextStyle(
                  fontSize: 11,
                  color: OwnerColors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            _DetailGroup(
              title: 'Rekonsiliasi Pembayaran',
              rows: [
                ('Subtotal Menu', _formatCurrency(subtotal)),
                ('Pajak PB1 (10%)', _formatCurrency(pb1)),
                ('Ongkir Pelanggan', _formatCurrency(item.deliveryFeeCharged)),
                (
                  'Biaya Aktual Kurir',
                  _formatCurrency(item.actualDeliveryCost),
                ),
                (
                  'Subsidi Ongkir Resto',
                  _formatCurrency(item.restaurantDeliverySubsidy),
                ),
                ('Total Pembayaran', _formatCurrency(item.totalPayment)),
              ],
              emphasizeLast: true,
            ),
            const SizedBox(height: 12),
            const _Badge(
              label: 'Mode Pemilik (Read-Only)',
              icon: Icons.visibility_outlined,
              background: OwnerColors.secondaryContainer,
              foreground: OwnerColors.onSecondaryContainer,
            ),
          ],
        ),
      ),
    );
  }
}

const _detailHeadingStyle = TextStyle(
  fontSize: 12,
  fontWeight: FontWeight.w700,
  color: OwnerColors.onSurface,
);

class _DetailGroup extends StatelessWidget {
  final String title;
  final List<(String, String)> rows;
  final bool emphasizeLast;

  const _DetailGroup({
    required this.title,
    required this.rows,
    this.emphasizeLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: _detailHeadingStyle),
        const SizedBox(height: 5),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: OwnerColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            children: [
              for (var index = 0; index < rows.length; index++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 4,
                        child: Text(
                          rows[index].$1,
                          style: TextStyle(
                            fontSize: 11,
                            color: OwnerColors.onSurfaceVariant,
                            fontWeight:
                                emphasizeLast && index == rows.length - 1
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 5,
                        child: Text(
                          rows[index].$2,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 11,
                            color: OwnerColors.onSurface,
                            fontWeight:
                                emphasizeLast && index == rows.length - 1
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptyDetail extends StatelessWidget {
  const _EmptyDetail();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 300,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: OwnerColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Text(
        'Pilih transaksi untuk melihat detail audit.',
        style: TextStyle(color: OwnerColors.onSurfaceVariant),
      ),
    );
  }
}

class _EmptyTable extends StatelessWidget {
  final String label;

  const _EmptyTable({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(30),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: OwnerColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: const TextStyle(color: OwnerColors.onSurfaceVariant),
      ),
    );
  }
}

double _weightedAverage(Iterable<({double value, int weight})> entries) {
  var totalWeight = 0;
  var weightedTotal = 0.0;
  for (final entry in entries) {
    totalWeight += entry.weight;
    weightedTotal += entry.value * entry.weight;
  }
  return totalWeight == 0 ? 0 : weightedTotal / totalWeight;
}

double _average(Iterable<int> values) {
  final list = values.toList();
  if (list.isEmpty) return 0;
  return list.reduce((total, value) => total + value) / list.length;
}

String _formatCurrency(int amount) {
  final digits = amount.abs().toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  return '${amount < 0 ? '- ' : ''}Rp $digits';
}

String _formatCompactCurrency(int amount) {
  if (amount >= 1000000) {
    return '${(amount / 1000000).toStringAsFixed(1)} jt';
  }
  if (amount >= 1000) return '${(amount / 1000).round()} rb';
  return amount.toString();
}

String _formatCount(int value) {
  return value.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
}

String _formatDate(DateTime date) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  return '${date.day.toString().padLeft(2, '0')} ${months[date.month - 1]} ${date.year}';
}

String _formatTime(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

String _formatDateTime(DateTime date) =>
    '${_formatDate(date)}, ${_formatTime(date)} WIB';
