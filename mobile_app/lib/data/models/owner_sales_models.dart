import 'package:intl/intl.dart';

class SalesDateRange {
  const SalesDateRange({
    required this.start,
    required this.endExclusive,
    required this.label,
  });

  final DateTime start;
  final DateTime endExclusive;
  final String label;

  factory SalesDateRange.today([DateTime? now]) {
    final today = _dateOnly(now ?? DateTime.now());
    return SalesDateRange(
      start: today,
      endExclusive: today.add(const Duration(days: 1)),
      label: 'Hari Ini',
    );
  }

  factory SalesDateRange.lastSevenDays([DateTime? now]) {
    final today = _dateOnly(now ?? DateTime.now());
    return SalesDateRange(
      start: today.subtract(const Duration(days: 6)),
      endExclusive: today.add(const Duration(days: 1)),
      label: '7 Hari Terakhir',
    );
  }

  factory SalesDateRange.thisMonth([DateTime? now]) {
    final date = now ?? DateTime.now();
    final start = DateTime(date.year, date.month);
    return SalesDateRange(
      start: start,
      endExclusive: DateTime(date.year, date.month + 1),
      label: 'Bulan Ini',
    );
  }

  factory SalesDateRange.custom(DateTime start, DateTime end) {
    final firstDay = _dateOnly(start);
    final lastDay = _dateOnly(end);
    if (lastDay.isBefore(firstDay)) {
      throw ArgumentError.value(
        end,
        'end',
        'Tanggal akhir sebelum tanggal awal',
      );
    }
    return SalesDateRange(
      start: firstDay,
      endExclusive: lastDay.add(const Duration(days: 1)),
      label:
          '${formatTanggalIndonesia(firstDay)} - ${formatTanggalIndonesia(lastDay)}',
    );
  }

  bool contains(DateTime date) =>
      !date.isBefore(start) && date.isBefore(endExclusive);
}

class DailySalesSummary {
  const DailySalesSummary({
    required this.date,
    required this.transactions,
    required this.grossSales,
    required this.netRevenue,
  });

  final DateTime date;
  final int transactions;
  final double grossSales;
  final double netRevenue;
}

class OwnerSalesSummary {
  const OwnerSalesSummary({
    required this.transactions,
    required this.grossSales,
    required this.netRevenue,
    required this.shippingFees,
    required this.dailySales,
  });

  const OwnerSalesSummary.empty()
    : transactions = 0,
      grossSales = 0,
      netRevenue = 0,
      shippingFees = 0,
      dailySales = const [];

  final int transactions;
  final double grossSales;
  final double netRevenue;
  final double shippingFees;
  final List<DailySalesSummary> dailySales;

  factory OwnerSalesSummary.fromOrders(
    Iterable<Map<String, dynamic>> orders, {
    required SalesDateRange period,
    String? locationId,
  }) {
    final daily = <DateTime, _DailyTotals>{};
    var transactionCount = 0;
    var productSales = 0.0;
    var shippingFees = 0.0;

    for (final order in orders) {
      if ('${order['payment_status']}'.toUpperCase() != 'PAID') continue;
      if (locationId != null && order['location_id'] != locationId) continue;

      final createdAtValue = order['created_at'];
      if (createdAtValue == null) {
        throw const FormatException(
          'Pesanan berbayar tidak memiliki created_at.',
        );
      }
      final createdAt = createdAtValue is DateTime
          ? createdAtValue.toLocal()
          : DateTime.parse(createdAtValue.toString()).toLocal();
      if (!period.contains(createdAt)) continue;

      final subtotal = _amount(order['subtotal_amount']);
      final shipping = _amount(order['shipping_fee'], nullMeansZero: true);
      transactionCount++;
      productSales += subtotal;
      shippingFees += shipping;

      final date = _dateOnly(createdAt);
      final totals = daily.putIfAbsent(date, _DailyTotals.new);
      totals.transactions++;
      totals.sales += subtotal;
    }

    final dailySales = daily.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return OwnerSalesSummary(
      transactions: transactionCount,
      grossSales: productSales,
      netRevenue: productSales,
      shippingFees: shippingFees,
      dailySales: dailySales
          .map(
            (entry) => DailySalesSummary(
              date: entry.key,
              transactions: entry.value.transactions,
              grossSales: entry.value.sales,
              netRevenue: entry.value.sales,
            ),
          )
          .toList(),
    );
  }
}

String formatRupiah(num amount) => NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp ',
  decimalDigits: 0,
).format(amount);

String formatTanggalIndonesia(DateTime date, {bool includeWeekday = false}) {
  const weekdays = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];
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
  final prefix = includeWeekday ? '${weekdays[date.weekday - 1]}, ' : '';
  return '$prefix${date.day} ${months[date.month - 1]} ${date.year}';
}

DateTime _dateOnly(DateTime date) => DateTime(date.year, date.month, date.day);

double _amount(dynamic value, {bool nullMeansZero = false}) {
  if (value is num) return value.toDouble();
  if (value == null && nullMeansZero) return 0;
  final amount = double.tryParse(value?.toString() ?? '');
  if (amount == null) {
    throw FormatException('Nilai nominal pesanan tidak valid: $value');
  }
  return amount;
}

class _DailyTotals {
  int transactions = 0;
  double sales = 0;
}
