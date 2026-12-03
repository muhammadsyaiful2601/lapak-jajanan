enum OwnerPaymentMethod { cash, qris }

extension OwnerPaymentMethodLabel on OwnerPaymentMethod {
  String get label => switch (this) {
    OwnerPaymentMethod.cash => 'Cash',
    OwnerPaymentMethod.qris => 'QRIS',
  };
}

enum OwnerOrderType { delivery, pickup }

extension OwnerOrderTypeLabel on OwnerOrderType {
  String get label => switch (this) {
    OwnerOrderType.delivery => 'Delivery',
    OwnerOrderType.pickup => 'Pickup',
  };
}

class AnalyticsMetric {
  const AnalyticsMetric({required this.orderCount, required this.revenue});

  final int orderCount;
  final double revenue;
}

class BestSellingMenu {
  const BestSellingMenu({
    required this.name,
    required this.quantitySold,
    required this.revenue,
  });

  final String name;
  final int quantitySold;
  final double revenue;
}

class OwnerAnalytics {
  const OwnerAnalytics({
    required this.completedOrderCount,
    required this.productRevenue,
    required this.paymentMethods,
    required this.orderTypes,
    required this.bestSellingMenus,
  });

  factory OwnerAnalytics.empty() => OwnerAnalytics.fromOrders(const []);

  factory OwnerAnalytics.fromOrders(
    Iterable<Map<String, dynamic>> orders, {
    int menuLimit = 5,
  }) {
    final paymentMetrics = <OwnerPaymentMethod, _MutableMetric>{
      for (final method in OwnerPaymentMethod.values) method: _MutableMetric(),
    };
    final orderTypeMetrics = <OwnerOrderType, _MutableMetric>{
      for (final type in OwnerOrderType.values) type: _MutableMetric(),
    };
    final menuMetrics = <String, _MutableMenuMetric>{};
    var completedOrderCount = 0;
    var productRevenue = 0.0;

    for (final order in orders) {
      if (_requiredString(
                order['order_status'],
                'order_status',
              ).toUpperCase() !=
              'SELESAI' ||
          _requiredString(
                order['payment_status'],
                'payment_status',
              ).toUpperCase() !=
              'PAID') {
        continue;
      }

      final paymentMethod = switch (_requiredString(
        order['payment_method'],
        'payment_method',
      ).toUpperCase()) {
        'CASH' => OwnerPaymentMethod.cash,
        'QRIS' => OwnerPaymentMethod.qris,
        final value => throw FormatException(
          'Metode pembayaran tidak dikenal: $value',
        ),
      };
      final orderType = switch (_requiredString(
        order['order_type'],
        'order_type',
      ).toUpperCase()) {
        'DELIVERY' => OwnerOrderType.delivery,
        'PICKUP' => OwnerOrderType.pickup,
        final value => throw FormatException(
          'Jenis pesanan tidak dikenal: $value',
        ),
      };
      final subtotal = _requiredNumber(
        order['subtotal_amount'],
        'subtotal_amount',
      ).toDouble();

      completedOrderCount++;
      productRevenue += subtotal;
      final paymentMetric = paymentMetrics[paymentMethod]!;
      paymentMetric.orderCount++;
      paymentMetric.revenue += subtotal;
      final orderTypeMetric = orderTypeMetrics[orderType]!;
      orderTypeMetric.orderCount++;
      orderTypeMetric.revenue += subtotal;

      final rawItems = order['order_items'];
      if (rawItems is! List) {
        throw const FormatException('order_items harus berupa daftar.');
      }
      for (final rawItem in rawItems) {
        if (rawItem is! Map) {
          throw const FormatException('Item pesanan harus berupa objek.');
        }
        final item = Map<String, dynamic>.from(rawItem);
        final name = _requiredString(item['menu_name'], 'menu_name').trim();
        final quantity = _requiredInteger(item['quantity'], 'quantity');
        final itemRevenue = _requiredNumber(
          item['subtotal'],
          'subtotal',
        ).toDouble();
        if (quantity <= 0 || name.isEmpty) {
          throw const FormatException('Data item menu tidak valid.');
        }
        menuMetrics.putIfAbsent(name, _MutableMenuMetric.new)
          ..quantitySold += quantity
          ..revenue += itemRevenue;
      }
    }

    final bestSellingMenus =
        menuMetrics.entries
            .map(
              (entry) => BestSellingMenu(
                name: entry.key,
                quantitySold: entry.value.quantitySold,
                revenue: entry.value.revenue,
              ),
            )
            .toList()
          ..sort((left, right) {
            final quantityComparison = right.quantitySold.compareTo(
              left.quantitySold,
            );
            if (quantityComparison != 0) return quantityComparison;
            final revenueComparison = right.revenue.compareTo(left.revenue);
            if (revenueComparison != 0) return revenueComparison;
            return left.name.toLowerCase().compareTo(right.name.toLowerCase());
          });

    return OwnerAnalytics(
      completedOrderCount: completedOrderCount,
      productRevenue: productRevenue,
      paymentMethods: Map.unmodifiable({
        for (final entry in paymentMetrics.entries)
          entry.key: AnalyticsMetric(
            orderCount: entry.value.orderCount,
            revenue: entry.value.revenue,
          ),
      }),
      orderTypes: Map.unmodifiable({
        for (final entry in orderTypeMetrics.entries)
          entry.key: AnalyticsMetric(
            orderCount: entry.value.orderCount,
            revenue: entry.value.revenue,
          ),
      }),
      bestSellingMenus: List.unmodifiable(
        bestSellingMenus.take(menuLimit < 0 ? 0 : menuLimit),
      ),
    );
  }

  final int completedOrderCount;
  final double productRevenue;
  final Map<OwnerPaymentMethod, AnalyticsMetric> paymentMethods;
  final Map<OwnerOrderType, AnalyticsMetric> orderTypes;
  final List<BestSellingMenu> bestSellingMenus;
}

class _MutableMetric {
  int orderCount = 0;
  double revenue = 0;
}

class _MutableMenuMetric {
  int quantitySold = 0;
  double revenue = 0;
}

String _requiredString(Object? value, String field) {
  if (value is String && value.isNotEmpty) return value;
  throw FormatException('$field harus berupa teks yang tidak kosong.');
}

num _requiredNumber(Object? value, String field) {
  if (value is num) return value;
  if (value is String) {
    final parsed = num.tryParse(value);
    if (parsed != null) return parsed;
  }
  throw FormatException('$field harus berupa angka.');
}

int _requiredInteger(Object? value, String field) {
  final number = _requiredNumber(value, field);
  if (number % 1 == 0) return number.toInt();
  throw FormatException('$field harus berupa bilangan bulat.');
}
