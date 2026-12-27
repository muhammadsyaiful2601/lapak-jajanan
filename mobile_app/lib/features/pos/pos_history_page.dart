import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lapak_jajanan/features/pos/data/pos_transaction_repository.dart';
import 'package:lapak_jajanan/features/pos/models/pos_models.dart' show rp;
import 'package:lapak_jajanan/features/pos/models/pos_transaction.dart';
import 'package:lapak_jajanan/features/pos/services/receipt_pdf_service.dart';
import 'package:lapak_jajanan/features/shared/widgets/admin_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lapak_jajanan/utils/error_message_helper.dart';

const _allCashiers = 'Semua kasir';
const _allValues = '';

class PosHistoryView extends ConsumerStatefulWidget {
  const PosHistoryView({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.description,
    this.initialSource,
  });

  final String eyebrow;
  final String title;
  final String description;
  final PosTransactionSource? initialSource;

  @override
  ConsumerState<PosHistoryView> createState() => _PosHistoryViewState();
}

class _PosHistoryViewState extends ConsumerState<PosHistoryView> {
  final _searchController = TextEditingController();
  late DateTimeRange _range;
  String _cashier = _allCashiers;
  String _method = _allValues;
  String _status = _allValues;
  String _source = _allValues;
  bool _advancedExpanded = false;
  bool _didInitAdvancedFilters = false;

  bool get _sourceLocked => widget.initialSource != null;

  int get _activeFilterCount => [
    _cashier != _allCashiers,
    _method.isNotEmpty,
    _status.isNotEmpty,
    !_sourceLocked && _source.isNotEmpty,
  ].where((active) => active).length;

  List<PosTransaction>? _transactions;
  StreamSubscription<List<PosTransaction>>? _subscription;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _range = _todayRange();
    _source = widget.initialSource?.name ?? _allValues;
    _listen();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInitAdvancedFilters) {
      _advancedExpanded = MediaQuery.of(context).size.width >= 840;
      _didInitAdvancedFilters = true;
    }
  }

  DateTimeRange _todayRange() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return DateTimeRange(start: today, end: today);
  }

  void _listen() {
    final repository = ref.read(posTransactionRepositoryProvider);
    _subscription = repository.watch().listen(
      (items) {
        if (!mounted) return;
        setState(() {
          _transactions = items;
          _loading = false;
          _error = null;
        });
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!mounted) return;
        setState(() {
          _error = error;
          _loading = false;
        });
      },
    );
    _refresh();
  }

  Future<void> _refresh() async {
    if (mounted) {
      setState(() {
        _loading = _transactions == null;
        _error = null;
      });
    }

    try {
      final items = await ref.read(posTransactionRepositoryProvider).refresh();
      if (!mounted) return;
      setState(() {
        _transactions = items;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  List<PosTransaction> get _filtered {
    final all = _transactions ?? const <PosTransaction>[];
    final query = _searchController.text.trim().toLowerCase();
    final start = DateTime(
      _range.start.year,
      _range.start.month,
      _range.start.day,
    );
    final end = DateTime(
      _range.end.year,
      _range.end.month,
      _range.end.day,
    ).add(const Duration(days: 1));

    return all.where((transaction) {
      if (transaction.createdAt.isBefore(start) ||
          !transaction.createdAt.isBefore(end)) {
        return false;
      }
      if (_cashier != _allCashiers && transaction.cashierName != _cashier) {
        return false;
      }
      if (_method.isNotEmpty && transaction.paymentMethod.name != _method) {
        return false;
      }
      if (_status.isNotEmpty && transaction.status.name != _status) {
        return false;
      }
      if (_source.isNotEmpty && transaction.source.name != _source) {
        return false;
      }
      if (query.isEmpty) return true;

      return transaction.invoiceNo.toLowerCase().contains(query) ||
          transaction.customerName.toLowerCase().contains(query) ||
          transaction.cashierName.toLowerCase().contains(query) ||
          transaction.items.any(
            (item) => item.name.toLowerCase().contains(query),
          );
    }).toList();
  }

  List<String> get _cashiers {
    final names = <String>{};
    for (final transaction in _transactions ?? const <PosTransaction>[]) {
      names.add(transaction.cashierName);
    }
    final sorted = names.toList()..sort();
    return sorted;
  }

  List<_PaymentSummary> get _paymentSummary {
    final filtered = _filtered.where((transaction) => transaction.isRevenue);
    return [
      for (final method in PosPaymentMethod.values)
        _PaymentSummary(
          method: method,
          count: filtered
              .where((transaction) => transaction.paymentMethod == method)
              .length,
          amount: filtered
              .where((transaction) => transaction.paymentMethod == method)
              .fold(0, (sum, transaction) => sum + transaction.total),
        ),
    ];
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _range,
      helpText: 'Pilih rentang tanggal transaksi',
      saveText: 'Terapkan',
    );
    if (picked != null && mounted) {
      setState(() => _range = picked);
    }
  }

  void _setQuickRange(int daysBack) {
    final today = DateTime.now();
    final end = DateTime(today.year, today.month, today.day);
    final start = end.subtract(Duration(days: daysBack));
    setState(() => _range = DateTimeRange(start: start, end: end));
  }

  void _setThisMonth() {
    final today = DateTime.now();
    setState(
      () => _range = DateTimeRange(
        start: DateTime(today.year, today.month, 1),
        end: DateTime(today.year, today.month, today.day),
      ),
    );
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _range = _todayRange();
      _cashier = _allCashiers;
      _method = _allValues;
      _status = _allValues;
      _source = widget.initialSource?.name ?? _allValues;
    });
  }

  Future<void> _openDetail(PosTransaction transaction) async {
    await showDialog<void>(
      context: context,
      builder: (_) => PosTransactionDetailDialog(transaction: transaction),
    );
    if (mounted) _refresh();
  }

  Future<void> _runPrint(
    Future<bool> Function() printAction,
    String label,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final started = await printAction();
      if (!mounted) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              started
                  ? '$label berhasil disiapkan. Lanjutkan dari dialog cetak.'
                  : 'Cetak $label dibatalkan.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } catch (error) {
      if (!mounted) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Gagal menyiapkan $label: ${friendlyErrorMessage(error)}',
            ),
            backgroundColor: AdminColors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  Future<void> _updateStatus(
    PosTransaction transaction,
    PosTransactionStatus status,
  ) async {
    if (transaction.isRemote) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Pesanan online bersifat read-only di sini. '
            'Ubah statusnya dari halaman Pesanan Pelanggan.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ubah status transaksi'),
        content: Text(
          'Ubah ${transaction.invoiceNo} menjadi "${status.label}"? '
          'Omzet halaman ini akan dihitung ulang.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Simpan perubahan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final changed = await ref
        .read(posTransactionRepositoryProvider)
        .updateStatus(transaction.id, status);
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            changed
                ? 'Status ${transaction.invoiceNo} diperbarui.'
                : 'Transaksi tidak ditemukan.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    final revenue = filtered.where((transaction) => transaction.isRevenue);
    final omzet = revenue.fold(
      0,
      (sum, transaction) => sum + transaction.total,
    );
    final average = revenue.isEmpty ? 0 : (omzet / revenue.length).round();
    final cancelled = filtered
        .where(
          (transaction) =>
              transaction.status == PosTransactionStatus.dibatalkan,
        )
        .length;
    final refunded = filtered
        .where(
          (transaction) => transaction.status == PosTransactionStatus.refund,
        )
        .length;
    final remoteError = ref
        .read(posTransactionRepositoryProvider)
        .lastRemoteError;

    return ListView(
      key: const Key('pos-history-scroll-view'),
      padding: const EdgeInsets.all(22),
      children: [
        AdminPageTitle(
          eyebrow: widget.eyebrow,
          title: widget.title,
          description: widget.description,
          action: OutlinedButton.icon(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Muat ulang'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AdminColors.primary,
              side: const BorderSide(color: AdminColors.border),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 12.0;
            final columns = constraints.maxWidth >= 1000 ? 4 : 2;
            final width =
                (constraints.maxWidth - spacing * (columns - 1)) / columns;
            return GridView.count(
              crossAxisCount: columns,
              mainAxisSpacing: spacing,
              crossAxisSpacing: spacing,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisExtent: 116,
              children: [
                AdminMetricCard(
                  width: width,
                  label: 'Total transaksi',
                  value: '${filtered.length}',
                  detail:
                      '${revenue.length} lunas • '
                      '${cancelled + refunded} non-omzet',
                  icon: Icons.receipt_long_outlined,
                ),
                AdminMetricCard(
                  width: width,
                  label: 'Omzet lunas',
                  value: rp(omzet),
                  detail: 'Sesuai filter aktif',
                  icon: Icons.payments_outlined,
                  tint: AdminColors.green,
                  background: AdminColors.greenSoft,
                ),
                AdminMetricCard(
                  width: width,
                  label: 'Rata-rata transaksi',
                  value: rp(average),
                  detail: 'Dari ${revenue.length} transaksi lunas',
                  icon: Icons.analytics_outlined,
                  background: const Color(0xFFF5DBCD),
                ),
                AdminMetricCard(
                  width: width,
                  label: 'Dibatalkan / refund',
                  value: '${cancelled + refunded}',
                  detail: '$cancelled dibatalkan • $refunded refund',
                  icon: Icons.assignment_return_outlined,
                  tint: AdminColors.red,
                  background: AdminColors.redSoft,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        AdminSectionCard(
          title: 'Filter & pencarian transaksi',
          subtitle:
              '${filtered.length} dari ${_transactions?.length ?? 0} transaksi ditampilkan',
          trailing: TextButton.icon(
            onPressed: _resetFilters,
            icon: const Icon(Icons.restart_alt, size: 17),
            label: const Text('Reset'),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Cari transaksi',
                  hintText: 'No. nota, pelanggan, kasir, menu...',
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Hapus pencarian',
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.close),
                        ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Center(
                      child: ActionChip(
                        label: const Text('Hari ini'),
                        avatar: const Icon(Icons.today, size: 16),
                        onPressed: () => _setQuickRange(0),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: ActionChip(
                        label: const Text('7 hari terakhir'),
                        avatar: const Icon(Icons.date_range, size: 16),
                        onPressed: () => _setQuickRange(6),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: ActionChip(
                        label: const Text('Bulan ini'),
                        avatar: const Icon(Icons.calendar_month, size: 16),
                        onPressed: _setThisMonth,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              InkWell(
                onTap: () =>
                    setState(() => _advancedExpanded = !_advancedExpanded),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.filter_alt_outlined, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        'Filter lanjutan',
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      if (_activeFilterCount > 0) ...[
                        const SizedBox(width: 6),
                        Text(
                          '($_activeFilterCount aktif)',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: AdminColors.muted),
                        ),
                      ],
                      const Spacer(),
                      Icon(
                        _advancedExpanded
                            ? Icons.expand_less
                            : Icons.expand_more,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
              if (_advancedExpanded)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      const gap = 12.0;
                      final maxWidth = constraints.maxWidth;
                      final columns = maxWidth >= 1080
                          ? 4
                          : maxWidth >= 660
                          ? 2
                          : 1;
                      final width = columns == 1
                          ? maxWidth
                          : (maxWidth - gap * (columns - 1)) / columns;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          SizedBox(
                            width: width,
                            child: _DateRangeField(
                              range: _range,
                              onTap: _pickRange,
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: DropdownButtonFormField<String>(
                              key: ValueKey('cashier-$_cashier'),
                              initialValue: _cashier,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Kasir',
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: _allCashiers,
                                  child: Text(_allCashiers),
                                ),
                                for (final cashier in _cashiers)
                                  DropdownMenuItem(
                                    value: cashier,
                                    child: Text(cashier),
                                  ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => _cashier = value);
                                }
                              },
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: DropdownButtonFormField<String>(
                              key: ValueKey('method-$_method'),
                              initialValue: _method,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Metode bayar',
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: _allValues,
                                  child: Text('Semua metode'),
                                ),
                                for (final method in PosPaymentMethod.values)
                                  DropdownMenuItem(
                                    value: method.name,
                                    child: Text(method.label),
                                  ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => _method = value);
                                }
                              },
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: DropdownButtonFormField<String>(
                              key: ValueKey('status-$_status'),
                              initialValue: _status,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Status',
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: _allValues,
                                  child: Text('Semua status'),
                                ),
                                for (final status
                                    in PosTransactionStatus.values)
                                  DropdownMenuItem(
                                    value: status.name,
                                    child: Text(status.label),
                                  ),
                              ],
                              onChanged: (value) {
                                if (value != null) {
                                  setState(() => _status = value);
                                }
                              },
                            ),
                          ),
                          if (!_sourceLocked)
                            SizedBox(
                              width: width,
                              child: DropdownButtonFormField<String>(
                                key: ValueKey('source-$_source'),
                                initialValue: _source,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Sumber pesanan',
                                ),
                                items: [
                                  const DropdownMenuItem(
                                    value: _allValues,
                                    child: Text('Semua sumber'),
                                  ),
                                  for (final source
                                      in PosTransactionSource.values)
                                    DropdownMenuItem(
                                      value: source.name,
                                      child: Text(source.label),
                                    ),
                                ],
                                onChanged: (value) {
                                  if (value != null) {
                                    setState(() => _source = value);
                                  }
                                },
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AdminSectionCard(
          title: 'Ringkasan metode pembayaran',
          subtitle: 'Hanya transaksi lunas yang dihitung sebagai omzet',
          child: LayoutBuilder(
            builder: (context, constraints) {
              const gap = 10.0;
              final columns = constraints.maxWidth >= 720 ? 4 : 2;
              final width =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final summary in _paymentSummary)
                    _PaymentSummaryChip(summary: summary, width: width),
                ],
              );
            },
          ),
        ),
        if (remoteError != null) ...[
          const SizedBox(height: 12),
          _InfoBanner(
            message:
                'Sinkronisasi pesanan dengan Supabase belum berhasil. '
                'Transaksi lokal tetap tersimpan. '
                '${friendlyErrorMessage(remoteError)}',
          ),
        ],
        const SizedBox(height: 16),
        _buildResults(filtered),
      ],
    );
  }

  Widget _buildResults(List<PosTransaction> filtered) {
    if (_loading && _transactions == null) {
      return const _ResultCard(child: _LoadingState());
    }
    if (_error != null && _transactions == null) {
      return _ResultCard(
        child: _ErrorState(error: _error!, onRetry: _refresh),
      );
    }
    if (filtered.isEmpty) {
      return _ResultCard(child: _EmptyState(onReset: _resetFilters));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 980) {
          return _TransactionTable(
            transactions: filtered,
            onDetail: _openDetail,
            onAction: _handleAction,
          );
        }
        return _TransactionCardList(
          transactions: filtered,
          onDetail: _openDetail,
          onAction: _handleAction,
        );
      },
    );
  }

  Future<void> _handleAction(
    PosTransaction transaction,
    _HistoryAction action,
  ) async {
    switch (action) {
      case _HistoryAction.detail:
        await _openDetail(transaction);
      case _HistoryAction.thermal58:
        await _runPrint(
          () => ReceiptPdfService.printThermal(transaction, ReceiptPaper.mm58),
          'Struk thermal 58 mm',
        );
      case _HistoryAction.thermal80:
        await _runPrint(
          () => ReceiptPdfService.printThermal(transaction, ReceiptPaper.mm80),
          'Struk thermal 80 mm',
        );
      case _HistoryAction.printPdf:
        await _runPrint(
          () => ReceiptPdfService.printDocument(transaction),
          'Invoice PDF',
        );
      case _HistoryAction.downloadPdf:
        await _runPrint(
          () => ReceiptPdfService.shareDocument(transaction),
          'Unduhan PDF',
        );
      case _HistoryAction.cancel:
        await _updateStatus(transaction, PosTransactionStatus.dibatalkan);
      case _HistoryAction.refund:
        await _updateStatus(transaction, PosTransactionStatus.refund);
    }
  }
}

class _DateRangeField extends StatelessWidget {
  const _DateRangeField({required this.range, required this.onTap});

  final DateTimeRange range;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Rentang tanggal',
          prefixIcon: Icon(Icons.date_range),
        ),
        child: Text(
          '${formatTransactionDateLong(range.start)} - '
          '${formatTransactionDateLong(range.end)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14),
        ),
      ),
    );
  }
}

class _TransactionTable extends StatelessWidget {
  const _TransactionTable({
    required this.transactions,
    required this.onDetail,
    required this.onAction,
  });

  final List<PosTransaction> transactions;
  final ValueChanged<PosTransaction> onDetail;
  final void Function(PosTransaction, _HistoryAction) onAction;

  static const _widths = <double>[150, 145, 140, 170, 105, 120, 100, 120];

  double get _tableWidth => _widths.fold(0, (sum, width) => sum + width);

  @override
  Widget build(BuildContext context) {
    return AdminSectionCard(
      title: 'Daftar transaksi',
      subtitle:
          '${transactions.length} transaksi • diurutkan dari yang paling baru',
      trailing: const _LiveBadge(),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: _tableWidth,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: AdminColors.soft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    for (var index = 0; index < _widths.length; index++)
                      _TableCell(
                        width: _widths[index],
                        child: Text(
                          const [
                            'No. Nota',
                            'Waktu',
                            'Kasir',
                            'Pelanggan',
                            'Metode',
                            'Total',
                            'Status',
                            'Aksi',
                          ][index],
                          style: const TextStyle(
                            fontSize: 10,
                            letterSpacing: 0.5,
                            fontWeight: FontWeight.w800,
                            color: AdminColors.muted,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              for (final transaction in transactions)
                _TransactionTableRow(
                  transaction: transaction,
                  widths: _widths,
                  onDetail: () => onDetail(transaction),
                  onAction: (action) => onAction(transaction, action),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TransactionTableRow extends StatelessWidget {
  const _TransactionTableRow({
    required this.transaction,
    required this.widths,
    required this.onDetail,
    required this.onAction,
  });

  final PosTransaction transaction;
  final List<double> widths;
  final VoidCallback onDetail;
  final ValueChanged<_HistoryAction> onAction;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onDetail,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AdminColors.border)),
          ),
          child: Row(
            children: [
              _TableCell(
                width: widths[0],
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      transaction.invoiceNo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AdminColors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      transaction.source.label,
                      style: const TextStyle(
                        fontSize: 10,
                        color: AdminColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              _TableCell(
                width: widths[1],
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(formatTransactionDate(transaction.createdAt)),
                    Text(
                      formatTransactionTime(transaction.createdAt),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AdminColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              _TableCell(
                width: widths[2],
                child: Text(
                  transaction.cashierName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _TableCell(
                width: widths[3],
                child: Text(
                  transaction.customerName.isEmpty
                      ? 'Pelanggan umum'
                      : transaction.customerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              _TableCell(
                width: widths[4],
                child: _MethodPill(method: transaction.paymentMethod),
              ),
              _TableCell(
                width: widths[5],
                child: Text(
                  rp(transaction.total),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: transaction.isRevenue
                        ? AdminColors.text
                        : AdminColors.muted,
                    decoration: transaction.isRevenue
                        ? null
                        : TextDecoration.lineThrough,
                  ),
                ),
              ),
              _TableCell(
                width: widths[6],
                child: _StatusPill(status: transaction.status),
              ),
              _TableCell(
                width: widths[7],
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: onDetail,
                      child: const Text('Detail'),
                    ),
                    _ActionMenu(transaction: transaction, onSelected: onAction),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TransactionCardList extends StatelessWidget {
  const _TransactionCardList({
    required this.transactions,
    required this.onDetail,
    required this.onAction,
  });

  final List<PosTransaction> transactions;
  final ValueChanged<PosTransaction> onDetail;
  final void Function(PosTransaction, _HistoryAction) onAction;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final transaction in transactions)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _TransactionCard(
              transaction: transaction,
              onDetail: () => onDetail(transaction),
              onAction: (action) => onAction(transaction, action),
            ),
          ),
      ],
    );
  }
}

class _TransactionCard extends StatelessWidget {
  const _TransactionCard({
    required this.transaction,
    required this.onDetail,
    required this.onAction,
  });

  final PosTransaction transaction;
  final VoidCallback onDetail;
  final ValueChanged<_HistoryAction> onAction;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onDetail,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          transaction.invoiceNo,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${formatTransactionDateTime(transaction.createdAt)}'
                          ' • ${transaction.source.label}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AdminColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _StatusPill(status: transaction.status),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                transaction.customerName.isEmpty
                    ? 'Pelanggan umum'
                    : transaction.customerName,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                'Kasir: ${transaction.cashierName} • '
                '${transaction.itemCount} item',
                style: const TextStyle(fontSize: 12, color: AdminColors.muted),
              ),
              const Divider(height: 20, color: AdminColors.border),
              Row(
                children: [
                  _MethodPill(method: transaction.paymentMethod),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      rp(transaction.total),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AdminColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  TextButton(onPressed: onDetail, child: const Text('Detail')),
                  _ActionMenu(transaction: transaction, onSelected: onAction),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionMenu extends StatelessWidget {
  const _ActionMenu({required this.transaction, required this.onSelected});

  final PosTransaction transaction;
  final ValueChanged<_HistoryAction> onSelected;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_HistoryAction>(
      tooltip: 'Aksi transaksi',
      icon: const Icon(Icons.more_vert, color: AdminColors.muted),
      onSelected: onSelected,
      itemBuilder: (context) => [
        const PopupMenuItem(
          value: _HistoryAction.detail,
          child: _MenuLabel(
            icon: Icons.visibility_outlined,
            label: 'Lihat detail',
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: _HistoryAction.thermal58,
          child: _MenuLabel(
            icon: Icons.print_outlined,
            label: 'Cetak thermal 58 mm',
          ),
        ),
        const PopupMenuItem(
          value: _HistoryAction.thermal80,
          child: _MenuLabel(
            icon: Icons.print_outlined,
            label: 'Cetak thermal 80 mm',
          ),
        ),
        const PopupMenuItem(
          value: _HistoryAction.printPdf,
          child: _MenuLabel(
            icon: Icons.picture_as_pdf_outlined,
            label: 'Cetak invoice PDF',
          ),
        ),
        const PopupMenuItem(
          value: _HistoryAction.downloadPdf,
          child: _MenuLabel(
            icon: Icons.download_outlined,
            label: 'Unduh / bagikan PDF',
          ),
        ),
        if (!transaction.isRemote) ...[
          const PopupMenuDivider(),
          PopupMenuItem(
            value: _HistoryAction.cancel,
            enabled: transaction.status == PosTransactionStatus.lunas,
            child: const _MenuLabel(
              icon: Icons.cancel_outlined,
              label: 'Batalkan transaksi',
              color: AdminColors.red,
            ),
          ),
          PopupMenuItem(
            value: _HistoryAction.refund,
            enabled: transaction.status == PosTransactionStatus.lunas,
            child: const _MenuLabel(
              icon: Icons.assignment_return_outlined,
              label: 'Tandai refund',
              color: Color(0xFFA35B00),
            ),
          ),
        ],
      ],
    );
  }
}

class _MenuLabel extends StatelessWidget {
  const _MenuLabel({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color ?? AdminColors.muted),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: color)),
      ],
    );
  }
}

class _TableCell extends StatelessWidget {
  const _TableCell({required this.width, required this.child});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: child,
      ),
    );
  }
}

class _MethodPill extends StatelessWidget {
  const _MethodPill({required this.method});

  final PosPaymentMethod method;

  @override
  Widget build(BuildContext context) {
    final (foreground, background) = switch (method) {
      PosPaymentMethod.tunai => (AdminColors.green, AdminColors.greenSoft),
      PosPaymentMethod.qris => (AdminColors.primary, const Color(0xFFF5DBCD)),
      PosPaymentMethod.transfer => (
        const Color(0xFF2F5AA8),
        const Color(0xFFE8EFFB),
      ),
      PosPaymentMethod.debit => (
        const Color(0xFF6B4BA1),
        const Color(0xFFF1ECFA),
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        method.label,
        style: TextStyle(
          color: foreground,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final PosTransactionStatus status;

  @override
  Widget build(BuildContext context) {
    final (foreground, background) = switch (status) {
      PosTransactionStatus.lunas => (AdminColors.green, AdminColors.greenSoft),
      PosTransactionStatus.dibatalkan => (AdminColors.red, AdminColors.redSoft),
      PosTransactionStatus.refund => (
        const Color(0xFFA35B00),
        const Color(0xFFFFF0D8),
      ),
      PosTransactionStatus.tertunda => (
        const Color(0xFF3B5BDB),
        const Color(0xFFE7EDFF),
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          color: foreground,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _PaymentSummary {
  const _PaymentSummary({
    required this.method,
    required this.count,
    required this.amount,
  });

  final PosPaymentMethod method;
  final int count;
  final int amount;
}

class _PaymentSummaryChip extends StatelessWidget {
  const _PaymentSummaryChip({required this.summary, required this.width});

  final _PaymentSummary summary;
  final double width;

  @override
  Widget build(BuildContext context) {
    final active = summary.count > 0;
    return Container(
      width: width,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: active ? AdminColors.soft : AdminColors.canvas,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AdminColors.border),
      ),
      child: Row(
        children: [
          Icon(
            switch (summary.method) {
              PosPaymentMethod.tunai => Icons.payments_outlined,
              PosPaymentMethod.qris => Icons.qr_code_2,
              PosPaymentMethod.transfer => Icons.account_balance_outlined,
              PosPaymentMethod.debit => Icons.credit_card_outlined,
            },
            size: 20,
            color: active ? AdminColors.primary : AdminColors.muted,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  summary.method.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AdminColors.muted,
                  ),
                ),
                Text(
                  '${summary.count} trx',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    color: AdminColors.muted,
                  ),
                ),
                Text(
                  rp(summary.amount),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: active ? AdminColors.text : AdminColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(padding: const EdgeInsets.all(18), child: child),
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 240,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 14),
            Text(
              'Memuat riwayat transaksi...',
              style: TextStyle(color: AdminColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 260,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              size: 44,
              color: AdminColors.red,
            ),
            const SizedBox(height: 10),
            const Text(
              'Riwayat transaksi gagal dimuat',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Text(
              friendlyErrorMessage(error),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AdminColors.muted),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba lagi'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onReset});

  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 260,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.receipt_long_outlined,
              size: 48,
              color: AdminColors.muted,
            ),
            const SizedBox(height: 10),
            const Text(
              'Belum ada transaksi pada filter ini',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 6),
            const Text(
              'Ubah rentang tanggal atau kata kunci, lalu coba lagi.',
              style: TextStyle(color: AdminColors.muted),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: onReset,
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Reset filter'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AdminColors.greenSoft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.bolt, size: 14, color: AdminColors.green),
          SizedBox(width: 4),
          Text(
            'Live',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AdminColors.green,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7E8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF0D9A8)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 18, color: Color(0xFFA35B00)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12, color: Color(0xFF6B4A12)),
            ),
          ),
        ],
      ),
    );
  }
}

enum _HistoryAction {
  detail,
  thermal58,
  thermal80,
  printPdf,
  downloadPdf,
  cancel,
  refund,
}

/// Dialog detail + aksi cetak untuk satu transaksi.
class PosTransactionDetailDialog extends ConsumerStatefulWidget {
  const PosTransactionDetailDialog({super.key, required this.transaction});

  final PosTransaction transaction;

  @override
  ConsumerState<PosTransactionDetailDialog> createState() =>
      _PosTransactionDetailDialogState();
}

class _PosTransactionDetailDialogState
    extends ConsumerState<PosTransactionDetailDialog> {
  late PosTransaction _transaction;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _transaction = widget.transaction;
  }

  Future<void> _runPrint(
    Future<bool> Function() printAction,
    String label,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final started = await printAction();
      if (!mounted) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              started
                  ? '$label berhasil disiapkan.'
                  : 'Cetak $label dibatalkan.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } catch (error) {
      if (!mounted) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Gagal menyiapkan $label: ${friendlyErrorMessage(error)}',
            ),
            backgroundColor: AdminColors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _updateStatus(PosTransactionStatus status) async {
    if (_transaction.isRemote) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Pesanan online bersifat read-only. '
            'Ubah status dari halaman Pesanan Pelanggan.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ubah status transaksi'),
        content: Text(
          'Ubah ${_transaction.invoiceNo} menjadi "${status.label}"?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final changed = await ref
        .read(posTransactionRepositoryProvider)
        .updateStatus(_transaction.id, status);
    if (!mounted) return;
    if (changed) {
      setState(() => _transaction = _transaction.copyWith(status: status));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Status ${_transaction.invoiceNo} diperbarui.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.88;
    final canChangeStatus =
        !_transaction.isRemote &&
        _transaction.status == PosTransactionStatus.lunas;

    return Dialog(
      backgroundColor: AdminColors.surface,
      insetPadding: const EdgeInsets.all(18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 720, maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 12, 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5DBCD),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.receipt_long_outlined,
                      color: AdminColors.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'DETAIL TRANSAKSI',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1,
                            color: AdminColors.primary,
                          ),
                        ),
                        Text(
                          _transaction.invoiceNo,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          formatTransactionDateTime(_transaction.createdAt),
                          style: const TextStyle(
                            fontSize: 12,
                            color: AdminColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _StatusPill(status: _transaction.status),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AdminColors.border),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 24,
                      runSpacing: 12,
                      children: [
                        _DetailInfo(
                          label: 'Kasir',
                          value: _transaction.cashierName,
                        ),
                        _DetailInfo(
                          label: 'Pelanggan',
                          value: _transaction.customerName.isEmpty
                              ? 'Pelanggan umum'
                              : _transaction.customerName,
                        ),
                        _DetailInfo(
                          label: 'Tipe pesanan',
                          value: _transaction.orderType.label,
                        ),
                        _DetailInfo(
                          label: 'Metode bayar',
                          value: _transaction.paymentMethod.label,
                        ),
                        _DetailInfo(
                          label: 'Sumber',
                          value: _transaction.source.label,
                        ),
                        _DetailInfo(
                          label: 'Jumlah item',
                          value: '${_transaction.itemCount} item',
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Item transaksi',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: AdminColors.soft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          for (
                            var index = 0;
                            index < _transaction.items.length;
                            index++
                          )
                            _DetailItemRow(
                              item: _transaction.items[index],
                              isLast: index == _transaction.items.length - 1,
                            ),
                          if (_transaction.items.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                'Tidak ada rincian item tersimpan.',
                                style: TextStyle(color: AdminColors.muted),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    LayoutBuilder(
                      builder: (context, constraints) => Align(
                        alignment: Alignment.centerRight,
                        child: SizedBox(
                          width: constraints.maxWidth < 290
                              ? constraints.maxWidth
                              : 290,
                          child: Column(
                            children: [
                              _TotalRow(
                                label: 'Subtotal',
                                value: rp(_transaction.subtotal),
                              ),
                              if (_transaction.discount > 0)
                                _TotalRow(
                                  label: 'Diskon',
                                  value: '-${rp(_transaction.discount)}',
                                  color: AdminColors.red,
                                ),
                              if (_transaction.shippingFee > 0)
                                _TotalRow(
                                  label: 'Ongkos kirim',
                                  value: rp(_transaction.shippingFee),
                                ),
                              const Divider(
                                height: 16,
                                color: AdminColors.border,
                              ),
                              _TotalRow(
                                label: 'TOTAL',
                                value: rp(_transaction.total),
                                bold: true,
                                color: AdminColors.primary,
                              ),
                              if (_transaction.cashReceived > 0) ...[
                                _TotalRow(
                                  label: 'Diterima',
                                  value: rp(_transaction.cashReceived),
                                ),
                                _TotalRow(
                                  label: 'Kembalian',
                                  value: rp(_transaction.cashChange),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_transaction.note.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF7E8),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFF0D9A8)),
                        ),
                        child: Text(
                          'Catatan: ${_transaction.note}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF6B4A12),
                          ),
                        ),
                      ),
                    ],
                    if (canChangeStatus) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          TextButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _updateStatus(
                                    PosTransactionStatus.dibatalkan,
                                  ),
                            icon: const Icon(
                              Icons.cancel_outlined,
                              size: 18,
                              color: AdminColors.red,
                            ),
                            label: const Text(
                              'Batalkan transaksi',
                              style: TextStyle(color: AdminColors.red),
                            ),
                          ),
                          const SizedBox(width: 4),
                          TextButton.icon(
                            onPressed: _busy
                                ? null
                                : () => _updateStatus(
                                    PosTransactionStatus.refund,
                                  ),
                            icon: const Icon(
                              Icons.assignment_return_outlined,
                              size: 18,
                              color: Color(0xFFA35B00),
                            ),
                            label: const Text(
                              'Tandai refund',
                              style: TextStyle(color: Color(0xFFA35B00)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: AdminColors.border),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  if (_busy) ...[
                    const LinearProgressIndicator(),
                    const SizedBox(height: 10),
                  ],
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.end,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _runPrint(
                                () => ReceiptPdfService.printThermal(
                                  _transaction,
                                  ReceiptPaper.mm58,
                                ),
                                'Struk thermal 58 mm',
                              ),
                        icon: const Icon(Icons.print_outlined, size: 18),
                        label: const Text('Thermal 58'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _runPrint(
                                () => ReceiptPdfService.printThermal(
                                  _transaction,
                                  ReceiptPaper.mm80,
                                ),
                                'Struk thermal 80 mm',
                              ),
                        icon: const Icon(Icons.print_outlined, size: 18),
                        label: const Text('Thermal 80'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _runPrint(
                                () => ReceiptPdfService.printDocument(
                                  _transaction,
                                ),
                                'Invoice PDF',
                              ),
                        icon: const Icon(
                          Icons.picture_as_pdf_outlined,
                          size: 18,
                        ),
                        label: const Text('Cetak PDF'),
                      ),
                      FilledButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _runPrint(
                                () => ReceiptPdfService.shareDocument(
                                  _transaction,
                                ),
                                'Unduhan PDF',
                              ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AdminColors.primary,
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.download_outlined, size: 18),
                        label: const Text('Unduh PDF'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailInfo extends StatelessWidget {
  const _DetailInfo({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 180,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 9,
              letterSpacing: 0.5,
              fontWeight: FontWeight.w700,
              color: AdminColors.muted,
            ),
          ),
          const SizedBox(height: 3),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _DetailItemRow extends StatelessWidget {
  const _DetailItemRow({required this.item, required this.isLast});

  final PosTransactionItem item;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: isLast
          ? null
          : const BoxDecoration(
              border: Border(bottom: BorderSide(color: AdminColors.border)),
            ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AdminColors.surface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '${item.qty}x',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (item.variant.isNotEmpty)
                  Text(
                    '+ ${item.variant}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AdminColors.primary,
                    ),
                  ),
                if (item.note.isNotEmpty)
                  Text(
                    'Catatan: ${item.note}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontStyle: FontStyle.italic,
                      color: AdminColors.muted,
                    ),
                  ),
                Text(
                  '@ ${rp(item.unitPrice)}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AdminColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            rp(item.subtotal),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.color,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: bold ? 13 : 12,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
              color: color ?? AdminColors.muted,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: bold ? 17 : 12,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
              color: color ?? AdminColors.text,
            ),
          ),
        ],
      ),
    );
  }
}
