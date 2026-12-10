import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/features/owner/models/owner_monitoring_model.dart';
import 'package:lapak_jajanan/features/owner/owner_monitoring_page.dart';

void main() {
  group('Owner monitoring aggregates', () {
    test(
      'financial totals and delivery fees follow period and outlet filters',
      () {
        final todayAll = _expectAggregate(
          OwnerMonitoringPeriod.today,
          OwnerMonitoringOutlet.all,
        );
        final todayTebet = _expectAggregate(
          OwnerMonitoringPeriod.today,
          OwnerMonitoringOutlet.tebet,
        );
        final todayPasar = _expectAggregate(
          OwnerMonitoringPeriod.today,
          OwnerMonitoringOutlet.pasarKuliner,
        );
        final sevenDaysAll = _expectAggregate(
          OwnerMonitoringPeriod.last7Days,
          OwnerMonitoringOutlet.all,
        );
        final sevenDaysTebet = _expectAggregate(
          OwnerMonitoringPeriod.last7Days,
          OwnerMonitoringOutlet.tebet,
        );
        final sevenDaysPasar = _expectAggregate(
          OwnerMonitoringPeriod.last7Days,
          OwnerMonitoringOutlet.pasarKuliner,
        );

        expect(todayAll.grossSales, lessThan(sevenDaysAll.grossSales));
        expect(
          todayAll.grossSales,
          todayTebet.grossSales + todayPasar.grossSales,
        );
        expect(
          sevenDaysAll.grossSales,
          sevenDaysTebet.grossSales + sevenDaysPasar.grossSales,
        );
        expect(todayTebet.grossSales, isNot(todayPasar.grossSales));
        expect(todayTebet.averageOrderValue, 34400);
        expect(todayPasar.averageOrderValue, 32700);
        expect(todayAll.totalDeliveryFees, 0);
        expect(sevenDaysTebet.totalDeliveryFees, greaterThan(0));
        expect(sevenDaysPasar.totalDeliveryFees, greaterThan(0));
        expect(
          sevenDaysAll.totalDeliveryFees,
          sevenDaysTebet.totalDeliveryFees + sevenDaysPasar.totalDeliveryFees,
        );
      },
    );
  });

  testWidgets('search and row selection update the read-only audit detail', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: OwnerMonitoringPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final searchField = find.byKey(
      const Key('owner-monitoring-transaction-search'),
    );
    await tester.ensureVisible(searchField);
    await tester.enterText(searchField, '#KD-5092');
    await tester.pumpAndSettle();

    final transactionId = find.descendant(
      of: find.byType(DataTable),
      matching: find.text('#KD-5092'),
    );
    expect(transactionId, findsOneWidget);
    expect(find.text('#KD-5093'), findsNothing);
    expect(find.text('Dine-in POS'), findsNothing);

    await tester.ensureVisible(transactionId);
    await tester.tap(transactionId);
    await tester.pumpAndSettle();

    expect(find.text('Detail Audit Transaksi'), findsOneWidget);
    expect(find.text('#KD-5092'), findsWidgets);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Rizky Ramadhan'),
      ),
      findsOneWidget,
    );
    expect(find.text('Subtotal Menu'), findsOneWidget);
    expect(find.text('Pajak PB1 (10%)'), findsOneWidget);
    expect(find.text('Ongkir Pelanggan'), findsOneWidget);
    expect(find.text('Referensi Gateway'), findsOneWidget);
    expect(find.text('Mode Pemilik (Read-Only)'), findsOneWidget);
    expect(find.text('Ubah Status'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

({
  int grossSales,
  int netRevenue,
  int pb1Tax,
  int averageOrderValue,
  int totalDeliveryFees,
})
_expectAggregate(OwnerMonitoringPeriod period, OwnerMonitoringOutlet outlet) {
  final metrics = OwnerMonitoringRepository.filterDailyMetrics(
    period: period,
    outlet: outlet,
  );
  final completedDeliveries =
      OwnerMonitoringRepository.filterDeliveryCostAuditItems(
        period: period,
        outlet: outlet,
      ).where((item) => item.isDelivery && item.isCompleted);
  final summary = OwnerMonitoringRepository.summarize(
    period: period,
    outlet: outlet,
  );
  final grossSales = metrics.fold<int>(
    0,
    (total, metric) => total + metric.grossSales,
  );
  final netRevenue = metrics.fold<int>(
    0,
    (total, metric) => total + metric.netRevenue,
  );
  final pb1Tax = metrics.fold<int>(0, (total, metric) => total + metric.pb1Tax);
  final discountAmount = metrics.fold<int>(
    0,
    (total, metric) => total + metric.discountAmount,
  );
  final transactionCount = metrics.fold<int>(
    0,
    (total, metric) => total + metric.transactionCount,
  );
  final totalDeliveryFees = completedDeliveries.fold<int>(
    0,
    (total, item) => total + item.deliveryFeeCharged,
  );

  expect(summary.grossSales, grossSales);
  expect(summary.netRevenue, netRevenue);
  expect(summary.totalDeliveryFeesCollected, totalDeliveryFees);
  expect(
    pb1Tax,
    metrics.fold<int>(
      0,
      (total, metric) => total + (metric.grossSales * 0.1).round(),
    ),
  );
  expect(netRevenue, grossSales - discountAmount - pb1Tax);
  return (
    grossSales: summary.grossSales,
    netRevenue: summary.netRevenue,
    pb1Tax: pb1Tax,
    averageOrderValue: transactionCount == 0
        ? 0
        : (grossSales / transactionCount).round(),
    totalDeliveryFees: summary.totalDeliveryFeesCollected,
  );
}
