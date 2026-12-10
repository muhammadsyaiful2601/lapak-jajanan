enum OwnerMonitoringPeriod { today, last7Days, thisMonth, last30Days }

extension OwnerMonitoringPeriodLabel on OwnerMonitoringPeriod {
  String get label => switch (this) {
    OwnerMonitoringPeriod.today => 'Hari Ini',
    OwnerMonitoringPeriod.last7Days => '7 Hari Terakhir',
    OwnerMonitoringPeriod.thisMonth => 'Bulan Ini',
    OwnerMonitoringPeriod.last30Days => '30 Hari Terakhir',
  };
}

enum OwnerMonitoringOutlet { all, tebet, pasarKuliner }

extension OwnerMonitoringOutletLabel on OwnerMonitoringOutlet {
  String get label => switch (this) {
    OwnerMonitoringOutlet.all => 'Semua Gerai',
    OwnerMonitoringOutlet.tebet => 'Senja Tebet',
    OwnerMonitoringOutlet.pasarKuliner => 'Pasar Kuliner',
  };

  String? get sourceOutlet => switch (this) {
    OwnerMonitoringOutlet.all => null,
    OwnerMonitoringOutlet.tebet => 'Senja Tebet',
    OwnerMonitoringOutlet.pasarKuliner => 'Pasar Kuliner',
  };
}

class DailyOperationalMetric {
  final DateTime date;
  final String dayLabel;
  final String outlet;
  final int transactionCount;
  final int itemsSold;
  final int averageOrderValue;
  final double averageKitchenProcessingMinutes;
  final double onTimeSlaPercent;
  final int discountAmount;
  final int pb1Tax;
  final int grossSales;
  final int netRevenue;

  const DailyOperationalMetric({
    required this.date,
    required this.dayLabel,
    required this.outlet,
    required this.transactionCount,
    required this.itemsSold,
    required this.averageOrderValue,
    required this.averageKitchenProcessingMinutes,
    required this.onTimeSlaPercent,
    required this.discountAmount,
    required this.pb1Tax,
    required this.grossSales,
    required this.netRevenue,
  });
}

class DeliveryCostAuditMenuItem {
  final String name;
  final int quantity;
  final int unitPrice;
  final List<String> specialNotes;

  const DeliveryCostAuditMenuItem({
    required this.name,
    required this.quantity,
    required this.unitPrice,
    this.specialNotes = const [],
  });
}

class DeliveryCostAuditItem {
  final String transactionId;
  final DateTime transactionTime;
  final String outlet;
  final String customerName;
  final String orderType;
  final String deliveryService;
  final double deliveryDistanceKm;
  final int deliveryFeeCharged;
  final int actualDeliveryCost;
  final int restaurantDeliverySubsidy;
  final String status;
  final String paymentMethod;
  final String? gatewayReference;
  final String cashierName;
  final List<DeliveryCostAuditMenuItem> menuItems;
  final String specialNotes;

  const DeliveryCostAuditItem({
    required this.transactionId,
    required this.transactionTime,
    required this.outlet,
    required this.customerName,
    required this.orderType,
    required this.deliveryService,
    required this.deliveryDistanceKm,
    required this.deliveryFeeCharged,
    required this.actualDeliveryCost,
    required this.restaurantDeliverySubsidy,
    required this.status,
    required this.paymentMethod,
    required this.gatewayReference,
    required this.cashierName,
    required this.menuItems,
    required this.specialNotes,
  });

  bool get isDelivery => orderType == 'Online Delivery';

  bool get isOnline =>
      orderType == 'Online Delivery' || orderType == 'Online Pickup';

  bool get isPos => orderType == 'Dine-in POS' || orderType == 'Walk-in POS';

  bool get isCompleted => status == 'Selesai';

  int get subtotalMenu => menuItems.fold<int>(
    0,
    (total, item) => total + item.quantity * item.unitPrice,
  );

  int get pb1Tax => (subtotalMenu * 0.1).round();

  int get totalPayment => subtotalMenu + pb1Tax + deliveryFeeCharged;
}

class OwnerMonitoringSummary {
  final int grossSales;
  final int netRevenue;
  final int totalDeliveryFeesCollected;
  final int averageDeliveryFee;
  final int totalActualDeliveryCost;
  final int totalRestaurantDeliverySubsidy;
  final int deliveryTransactionCount;
  final int onlineTransactionCount;
  final int posTransactionCount;
  final double onlineVolumeRatioPercent;
  final double posVolumeRatioPercent;
  final double onlineToPosRatio;

  const OwnerMonitoringSummary({
    required this.grossSales,
    required this.netRevenue,
    required this.totalDeliveryFeesCollected,
    required this.averageDeliveryFee,
    required this.totalActualDeliveryCost,
    required this.totalRestaurantDeliverySubsidy,
    required this.deliveryTransactionCount,
    required this.onlineTransactionCount,
    required this.posTransactionCount,
    required this.onlineVolumeRatioPercent,
    required this.posVolumeRatioPercent,
    required this.onlineToPosRatio,
  });
}

class OwnerMonitoringRepository {
  OwnerMonitoringRepository._();

  static final DateTime sampleEndDate = DateTime(2023, 10, 24);

  static final List<DailyOperationalMetric> dailyMetrics = List.unmodifiable(
    _buildDailyMetrics(),
  );

  static final List<DeliveryCostAuditItem> deliveryCostAuditItems =
      List.unmodifiable(_buildAuditItems());

  static List<DailyOperationalMetric> filterDailyMetrics({
    OwnerMonitoringPeriod period = OwnerMonitoringPeriod.today,
    OwnerMonitoringOutlet outlet = OwnerMonitoringOutlet.all,
  }) {
    return dailyMetrics
        .where(
          (metric) =>
              _matchesPeriod(metric.date, period) &&
              _matchesOutlet(metric.outlet, outlet),
        )
        .toList();
  }

  static List<DeliveryCostAuditItem> filterDeliveryCostAuditItems({
    OwnerMonitoringPeriod period = OwnerMonitoringPeriod.today,
    OwnerMonitoringOutlet outlet = OwnerMonitoringOutlet.all,
  }) {
    return deliveryCostAuditItems
        .where(
          (item) =>
              _matchesPeriod(item.transactionTime, period) &&
              _matchesOutlet(item.outlet, outlet),
        )
        .toList();
  }

  static OwnerMonitoringSummary summarize({
    OwnerMonitoringPeriod period = OwnerMonitoringPeriod.today,
    OwnerMonitoringOutlet outlet = OwnerMonitoringOutlet.all,
  }) {
    final metrics = filterDailyMetrics(period: period, outlet: outlet);
    final completed = filterDeliveryCostAuditItems(
      period: period,
      outlet: outlet,
    ).where((item) => item.isCompleted).toList();
    final deliveries = completed.where((item) => item.isDelivery).toList();
    final onlineCount = completed.where((item) => item.isOnline).length;
    final posCount = completed.where((item) => item.isPos).length;
    final totalVolume = onlineCount + posCount;
    final totalDeliveryFees = deliveries.fold<int>(
      0,
      (total, item) => total + item.deliveryFeeCharged,
    );

    return OwnerMonitoringSummary(
      grossSales: metrics.fold<int>(
        0,
        (total, metric) => total + metric.grossSales,
      ),
      netRevenue: metrics.fold<int>(
        0,
        (total, metric) => total + metric.netRevenue,
      ),
      totalDeliveryFeesCollected: totalDeliveryFees,
      averageDeliveryFee: deliveries.isEmpty
          ? 0
          : (totalDeliveryFees / deliveries.length).round(),
      totalActualDeliveryCost: deliveries.fold<int>(
        0,
        (total, item) => total + item.actualDeliveryCost,
      ),
      totalRestaurantDeliverySubsidy: deliveries.fold<int>(
        0,
        (total, item) => total + item.restaurantDeliverySubsidy,
      ),
      deliveryTransactionCount: deliveries.length,
      onlineTransactionCount: onlineCount,
      posTransactionCount: posCount,
      onlineVolumeRatioPercent: totalVolume == 0
          ? 0
          : onlineCount / totalVolume * 100,
      posVolumeRatioPercent: totalVolume == 0
          ? 0
          : posCount / totalVolume * 100,
      onlineToPosRatio: posCount == 0 ? 0 : onlineCount / posCount,
    );
  }

  static bool _matchesOutlet(String outlet, OwnerMonitoringOutlet filter) {
    final sourceOutlet = filter.sourceOutlet;
    return sourceOutlet == null || outlet == sourceOutlet;
  }

  static bool _matchesPeriod(DateTime date, OwnerMonitoringPeriod period) {
    final day = DateTime(date.year, date.month, date.day);
    final end = DateTime(
      sampleEndDate.year,
      sampleEndDate.month,
      sampleEndDate.day,
    );
    final start = switch (period) {
      OwnerMonitoringPeriod.today => end,
      OwnerMonitoringPeriod.last7Days => end.subtract(const Duration(days: 6)),
      OwnerMonitoringPeriod.thisMonth => DateTime(end.year, end.month),
      OwnerMonitoringPeriod.last30Days => end.subtract(
        const Duration(days: 29),
      ),
    };
    return !day.isBefore(start) && !day.isAfter(end);
  }

  static List<DailyOperationalMetric> _buildDailyMetrics() {
    const outlets = ['Senja Tebet', 'Pasar Kuliner'];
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
    final metrics = <DailyOperationalMetric>[];

    for (var daysAgo = 29; daysAgo >= 0; daysAgo--) {
      final date = sampleEndDate.subtract(Duration(days: daysAgo));
      final isWeekend = date.weekday >= DateTime.friday;
      for (var outletIndex = 0; outletIndex < outlets.length; outletIndex++) {
        final variation = (date.day * 7 + outletIndex * 11) % 13 - 6;
        final transactionCount =
            (outletIndex == 0 ? 102 : 88) + (isWeekend ? 16 : 0) + variation;
        final grossSales =
            transactionCount * (outletIndex == 0 ? 34400 : 32700);
        final discountAmount = (grossSales * (0.025 + outletIndex * 0.003))
            .round();
        final pb1Tax = (grossSales * 0.1).round();
        final netRevenue = grossSales - discountAmount - pb1Tax;
        final itemsSold = transactionCount * (outletIndex == 0 ? 2.6 : 2.4);

        metrics.add(
          DailyOperationalMetric(
            date: date,
            dayLabel:
                '${weekdays[date.weekday - 1]}, ${date.day} ${months[date.month - 1]}',
            outlet: outlets[outletIndex],
            transactionCount: transactionCount,
            itemsSold: itemsSold.round(),
            averageOrderValue: (grossSales / transactionCount).round(),
            averageKitchenProcessingMinutes:
                8.5 + ((date.day + outletIndex * 3) % 7) * 0.8,
            onTimeSlaPercent: 88.0 + ((date.day * 3 + outletIndex * 5) % 10),
            discountAmount: discountAmount,
            pb1Tax: pb1Tax,
            grossSales: grossSales,
            netRevenue: netRevenue,
          ),
        );
      }
    }

    return metrics;
  }

  static List<DeliveryCostAuditItem> _buildAuditItems() {
    const outlets = ['Senja Tebet', 'Pasar Kuliner'];
    const customers = [
      'Aditia Pratama',
      'Dian Sastrowidjoyo',
      'Rizky Ramadhan',
      'Nadia Paramita',
      'Fajar Maulana',
      'Salsa Putri',
    ];
    const cashiers = [
      'Bambang I. (KSR-01)',
      'Nisa A. (KSR-02)',
      'Rudi S. (KSR-03)',
      'Maya P. (KSR-04)',
    ];
    const menuNames = [
      'Bakmie Spesial Komplit',
      'Dimsum Mentai Bakar (4 Pcs)',
      'Es Kopi Susu Lapak Aren',
      'Telur Gulung Mozzarella',
    ];
    const menuPrices = [31000, 24000, 18000, 14000];
    final items = <DeliveryCostAuditItem>[];

    for (var daysAgo = 29; daysAgo >= 0; daysAgo--) {
      final date = sampleEndDate.subtract(Duration(days: daysAgo));
      for (var slot = 0; slot < 4; slot++) {
        final sequence = (29 - daysAgo) * 4 + slot;
        final isDelivery = slot == 0;
        final isPickup = slot == 1;
        final isOnline = isDelivery || isPickup;
        final outlet = outlets[(date.day + slot) % outlets.length];
        final transactionTime = DateTime(
          date.year,
          date.month,
          date.day,
          11 + slot * 2,
          (date.day * 3 + slot * 7) % 60,
        );
        final status = switch (sequence) {
          116 => 'Diproses',
          37 => 'Dibatalkan',
          _ => 'Selesai',
        };
        final deliveryFee = isDelivery ? 8000 + (sequence % 5) * 1500 : 0;
        final actualDeliveryCost = isDelivery
            ? 12500 + (sequence % 6) * 1600
            : 0;
        final orderType = switch (slot) {
          0 => 'Online Delivery',
          1 => 'Online Pickup',
          2 => 'Dine-in POS',
          _ => 'Walk-in POS',
        };
        final transactionId = isOnline
            ? '#KD-${(5000 + sequence).toString().padLeft(4, '0')}'
            : '#TRX-${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}-${(slot + 1).toString().padLeft(4, '0')}';
        final paymentMethod = switch (slot) {
          0 => sequence.isEven ? 'GoPay' : 'ShopeePay',
          1 => 'QRIS Dinamis',
          2 => sequence.isEven ? 'QRIS Dinamis' : 'Tunai Kasir',
          _ => 'Tunai Kasir',
        };
        final menuIndex = sequence % menuNames.length;
        final isCash = paymentMethod == 'Tunai Kasir';

        items.add(
          DeliveryCostAuditItem(
            transactionId: transactionId,
            transactionTime: transactionTime,
            outlet: outlet,
            customerName: customers[sequence % customers.length],
            orderType: orderType,
            deliveryService: isDelivery
                ? const ['GrabExpress', 'GoSend', 'Kurir Resto'][sequence % 3]
                : isPickup
                ? 'Ambil Mandiri'
                : 'Meja',
            deliveryDistanceKm: isDelivery ? 1.2 + (sequence % 9) * 0.45 : 0,
            deliveryFeeCharged: deliveryFee,
            actualDeliveryCost: actualDeliveryCost,
            restaurantDeliverySubsidy: isDelivery
                ? (actualDeliveryCost - deliveryFee).clamp(
                    0,
                    actualDeliveryCost,
                  )
                : 0,
            status: status,
            paymentMethod: paymentMethod,
            gatewayReference: isCash
                ? null
                : 'GW-${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}-${sequence.toString().padLeft(4, '0')}',
            cashierName: cashiers[sequence % cashiers.length],
            menuItems: [
              DeliveryCostAuditMenuItem(
                name: menuNames[menuIndex],
                quantity: 1 + sequence % 2,
                unitPrice: menuPrices[menuIndex],
                specialNotes: sequence % 3 == 0
                    ? const ['Variasi: Mie karet, sambal dipisah']
                    : sequence % 3 == 1
                    ? const ['Topping: ekstra saus mentai']
                    : const [],
              ),
              if (sequence % 2 == 0)
                DeliveryCostAuditMenuItem(
                  name: menuNames[(menuIndex + 1) % menuNames.length],
                  quantity: 1,
                  unitPrice: menuPrices[(menuIndex + 1) % menuNames.length],
                ),
            ],
            specialNotes: isDelivery
                ? 'Tolong sertakan tisu dan alat makan.'
                : isPickup
                ? 'Pesanan disiapkan untuk ambil mandiri.'
                : slot == 2
                ? 'Catatan pesanan meja ${slot + 1}.'
                : 'Dibungkus untuk dibawa.',
          ),
        );
      }
    }

    return items;
  }
}
