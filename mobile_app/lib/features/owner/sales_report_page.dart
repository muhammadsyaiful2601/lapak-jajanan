import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/core/config/app_config.dart';
import 'package:lapak_jajanan/data/models/owner_sales_models.dart';
import 'package:lapak_jajanan/data/services/supabase_service.dart';

import '../../core/theme/owner_theme.dart';

class SalesReportPage extends ConsumerStatefulWidget {
  const SalesReportPage({super.key});

  @override
  ConsumerState<SalesReportPage> createState() => _SalesReportPageState();
}

class _SalesReportPageState extends ConsumerState<SalesReportPage> {
  SalesDateRange _period = SalesDateRange.lastSevenDays();
  int _selectedPreset = 1;
  String? _locationId;
  List<Map<String, dynamic>> _locations = const [];
  OwnerSalesSummary _summary = const OwnerSalesSummary.empty();
  Object? _loadError;
  bool _isLoading = true;
  int _requestVersion = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSales());
  }

  Future<void> _loadSales() async {
    if (!AppConfig.isConfigured) {
      if (mounted) {
        setState(() {
          _summary = const OwnerSalesSummary.empty();
          _isLoading = false;
        });
      }
      return;
    }

    final requestVersion = ++_requestVersion;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final service = ref.read(supabaseServiceProvider);
      final results = await Future.wait<List<Map<String, dynamic>>>([
        service.fetchSalesOrders(
          start: _period.start,
          endExclusive: _period.endExclusive,
          locationId: _locationId,
        ),
        _locations.isEmpty
            ? service.fetchLocations()
            : Future.value(_locations),
      ]);
      final orders = results.first;
      _locations = results.last;
      final summary = OwnerSalesSummary.fromOrders(
        orders,
        period: _period,
        locationId: _locationId,
      );
      if (!mounted || requestVersion != _requestVersion) return;
      setState(() {
        _summary = summary;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || requestVersion != _requestVersion) return;
      setState(() {
        _loadError = error;
        _isLoading = false;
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
    final initialStart = _period.start;
    final initialEnd = _period.endExclusive.subtract(const Duration(days: 1));
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: initialStart, end: initialEnd),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Laporan Penjualan & Pendapatan Usaha',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            color: OwnerColors.onSurface,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Pantau transaksi berhasil dan pendapatan produk berdasarkan periode dan lokasi.',
          style: TextStyle(fontSize: 13.5, color: OwnerColors.onSurfaceVariant),
        ),
        const SizedBox(height: 18),
        _buildFilters(),
        const SizedBox(height: 16),
        if (!AppConfig.isConfigured) _buildNotConfiguredMessage(),
        if (_loadError != null) _buildErrorMessage(),
        if (_isLoading)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_loadError == null) ...[
          _buildSummaryCards(),
          const SizedBox(height: 16),
          _buildDailyReport(),
        ],
      ],
    );
  }

  Widget _buildFilters() {
    const presets = ['Hari Ini', '7 Hari Terakhir', 'Bulan Ini'];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: OwnerColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ...List.generate(presets.length, (index) {
            return ChoiceChip(
              key: Key('owner-sales-period-$index'),
              label: Text(presets[index]),
              selected: _selectedPreset == index,
              onSelected: (_) => _selectPreset(index),
            );
          }),
          OutlinedButton.icon(
            key: const Key('owner-sales-custom-period'),
            onPressed: _selectCustomPeriod,
            icon: const Icon(Icons.date_range_rounded, size: 18),
            label: Text(
              _selectedPreset == -1 ? _period.label : 'Pilih Tanggal',
            ),
          ),
          SizedBox(
            width: 220,
            child: DropdownButtonFormField<String?>(
              key: const Key('owner-sales-location'),
              initialValue: _locationId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Lokasi',
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Semua Lokasi'),
                ),
                ..._locations.map(
                  (location) => DropdownMenuItem<String?>(
                    value: location['id']?.toString(),
                    child: Text(
                      location['name']?.toString() ?? 'Lokasi',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              onChanged: (value) {
                setState(() => _locationId = value);
                unawaited(_loadSales());
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotConfiguredMessage() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: OwnerColors.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Text(
        'Hubungkan Supabase untuk memuat laporan penjualan.',
        style: TextStyle(color: OwnerColors.onSecondaryContainer),
      ),
    );
  }

  Widget _buildErrorMessage() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: OwnerColors.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Gagal memuat laporan: $_loadError',
              style: const TextStyle(color: OwnerColors.error),
            ),
          ),
          TextButton(onPressed: _loadSales, child: const Text('Coba lagi')),
        ],
      ),
    );
  }

  Widget _buildSummaryCards() {
    final metrics = [
      ('Total Penjualan', formatRupiah(_summary.grossSales)),
      ('Pendapatan Bersih', formatRupiah(_summary.netRevenue)),
      ('Transaksi Berhasil', '${_summary.transactions}'),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 760
            ? 3
            : constraints.maxWidth >= 480
            ? 2
            : 1;
        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: columns == 1 ? 2 : 2.4,
          children: metrics.map((metric) {
            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: OwnerColors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    metric.$1,
                    style: const TextStyle(
                      fontSize: 12,
                      color: OwnerColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    metric.$2,
                    key: Key('owner-sales-metric-${metric.$1}'),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: OwnerColors.primary,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildDailyReport() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: OwnerColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Rincian Penjualan Harian — ${_period.label}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text(
            'Pendapatan dihitung dari subtotal produk tanpa ongkir. Skema belum mencatat potongan, sehingga penjualan dan pendapatan bernilai sama.',
            style: TextStyle(fontSize: 12, color: OwnerColors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          if (_summary.dailySales.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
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
                rows: _summary.dailySales.map((day) {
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
}
