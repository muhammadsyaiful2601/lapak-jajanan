import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/data/models/owner_sales_models.dart';

void main() {
  group('OwnerSalesSummary', () {
    final period = SalesDateRange.custom(
      DateTime(2026, 12, 1),
      DateTime(2026, 12, 3),
    );
    final orders = [
      {
        'payment_status': 'PAID',
        'location_id': 'north',
        'subtotal_amount': '12000.00',
        'shipping_fee': '5000.00',
        'created_at': '2026-12-01T10:00:00+07:00',
      },
      {
        'payment_status': 'paid',
        'location_id': 'north',
        'subtotal_amount': 8000,
        'shipping_fee': 0,
        'created_at': '2026-12-03T23:59:59+07:00',
      },
      {
        'payment_status': 'PENDING',
        'location_id': 'north',
        'subtotal_amount': 50000,
        'shipping_fee': 0,
        'created_at': '2026-12-02T12:00:00+07:00',
      },
      {
        'payment_status': 'PAID',
        'location_id': 'south',
        'subtotal_amount': 30000,
        'shipping_fee': 4000,
        'created_at': '2026-12-02T12:00:00+07:00',
      },
      {
        'payment_status': 'PAID',
        'location_id': 'north',
        'subtotal_amount': 100000,
        'shipping_fee': 0,
        'created_at': '2026-12-04T00:00:00+07:00',
      },
    ];

    test('counts only paid orders in the inclusive date/location filters', () {
      final summary = OwnerSalesSummary.fromOrders(
        orders,
        period: period,
        locationId: 'north',
      );

      expect(summary.transactions, 2);
      expect(summary.grossSales, 20000);
      expect(summary.netRevenue, 20000);
      expect(summary.shippingFees, 5000);
      expect(summary.dailySales, hasLength(2));
      expect(summary.dailySales.first.transactions, 1);
      expect(summary.dailySales.last.grossSales, 8000);
    });

    test('custom period includes the selected final day', () {
      expect(period.contains(DateTime(2026, 12, 3, 23, 59, 59)), isTrue);
      expect(period.contains(DateTime(2026, 12, 4)), isFalse);
    });

    test('period presets use local calendar days', () {
      final now = DateTime(2026, 12, 3, 18);

      expect(SalesDateRange.today(now).start, DateTime(2026, 12, 3));
      expect(
        SalesDateRange.today(now).endExclusive,
        DateTime(2026, 12, 4),
      );
      expect(
        SalesDateRange.lastSevenDays(now).start,
        DateTime(2026, 11, 27),
      );
      expect(
        SalesDateRange.thisMonth(now).endExclusive,
        DateTime(2027, 1, 1),
      );
    });

    test('formats Indonesian Rupiah without fractions', () {
      expect(formatRupiah(20000), 'Rp 20.000');
    });

    test('rejects custom periods whose end precedes their start', () {
      expect(
        () =>
            SalesDateRange.custom(DateTime(2026, 12, 4), DateTime(2026, 12, 3)),
        throwsArgumentError,
      );
    });
  });
}
