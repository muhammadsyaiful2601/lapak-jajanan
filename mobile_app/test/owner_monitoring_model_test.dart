import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/features/owner/models/owner_monitoring_model.dart';

void main() {
  test('period filters cover their inclusive date windows', () {
    final today = OwnerMonitoringRepository.filterDailyMetrics();
    final sevenDays = OwnerMonitoringRepository.filterDailyMetrics(
      period: OwnerMonitoringPeriod.last7Days,
    );
    final month = OwnerMonitoringRepository.filterDailyMetrics(
      period: OwnerMonitoringPeriod.thisMonth,
    );
    final thirtyDays = OwnerMonitoringRepository.filterDailyMetrics(
      period: OwnerMonitoringPeriod.last30Days,
    );

    expect(today, hasLength(2));
    expect(sevenDays, hasLength(14));
    expect(month, hasLength(48));
    expect(thirtyDays, hasLength(60));
    expect(
      today.every((metric) => metric.dayLabel == 'Selasa, 24 Okt'),
      isTrue,
    );
  });

  test('outlet filter labels map to the source outlet names', () {
    final tebet = OwnerMonitoringRepository.filterDailyMetrics(
      period: OwnerMonitoringPeriod.today,
      outlet: OwnerMonitoringOutlet.tebet,
    );
    final pasarKuliner = OwnerMonitoringRepository.filterDailyMetrics(
      period: OwnerMonitoringPeriod.today,
      outlet: OwnerMonitoringOutlet.pasarKuliner,
    );

    expect(OwnerMonitoringOutlet.tebet.label, 'Senja Tebet');
    expect(OwnerMonitoringOutlet.pasarKuliner.label, 'Pasar Kuliner');
    expect(tebet.map((metric) => metric.outlet), ['Senja Tebet']);
    expect(pasarKuliner.map((metric) => metric.outlet), ['Pasar Kuliner']);
  });

  test('summary aggregates completed delivery costs and online versus POS', () {
    final summary = OwnerMonitoringRepository.summarize(
      period: OwnerMonitoringPeriod.today,
    );
    final dailyMetrics = OwnerMonitoringRepository.filterDailyMetrics();
    final completed = OwnerMonitoringRepository.filterDeliveryCostAuditItems()
        .where((item) => item.isCompleted)
        .toList();
    final deliveries = completed.where((item) => item.isDelivery).toList();
    final onlineCount = completed.where((item) => item.isOnline).length;
    final posCount = completed.where((item) => item.isPos).length;

    expect(
      summary.grossSales,
      dailyMetrics.fold<int>(0, (total, item) => total + item.grossSales),
    );
    expect(
      summary.totalDeliveryFeesCollected,
      deliveries.fold<int>(0, (total, item) => total + item.deliveryFeeCharged),
    );
    expect(summary.deliveryTransactionCount, deliveries.length);
    expect(summary.onlineTransactionCount, onlineCount);
    expect(summary.posTransactionCount, posCount);
    expect(
      summary.onlineVolumeRatioPercent + summary.posVolumeRatioPercent,
      closeTo(100, 0.001),
    );
  });

  test('summary excludes canceled orders from online and POS volume', () {
    final summary = OwnerMonitoringRepository.summarize(
      period: OwnerMonitoringPeriod.last30Days,
    );
    final auditItems = OwnerMonitoringRepository.filterDeliveryCostAuditItems(
      period: OwnerMonitoringPeriod.last30Days,
    );

    expect(
      auditItems.where((item) => item.status == 'Dibatalkan'),
      hasLength(1),
    );
    expect(summary.onlineTransactionCount, 58);
    expect(summary.posTransactionCount, 60);
  });

  test('daily net revenue subtracts discount and PB1 from gross sales', () {
    for (final metric in OwnerMonitoringRepository.dailyMetrics) {
      expect(
        metric.netRevenue,
        metric.grossSales - metric.discountAmount - metric.pb1Tax,
      );
      expect(metric.pb1Tax, (metric.grossSales * 0.1).round());
    }
  });
}
