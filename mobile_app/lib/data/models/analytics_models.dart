class DailySalesData {
  final String dayLabel;
  final String fullDate;
  final double grossMillion;
  final double netMillion;
  final int transactions;
  final int itemsSold;
  final String aov;
  final String discount;
  final String pb1;
  final String grossFormatted;
  final String netFormatted;
  final bool isPeak;
  final bool isToday;

  const DailySalesData({
    required this.dayLabel,
    required this.fullDate,
    required this.grossMillion,
    required this.netMillion,
    required this.transactions,
    required this.itemsSold,
    required this.aov,
    required this.discount,
    required this.pb1,
    required this.grossFormatted,
    required this.netFormatted,
    this.isPeak = false,
    this.isToday = false,
  });
}

class OrderItemDetail {
  final String name;
  final String price;
  final List<String> notes;

  const OrderItemDetail({
    required this.name,
    required this.price,
    required this.notes,
  });
}

class TransactionRecord {
  final String id;
  final String terminalInfo;
  final String time;
  final String outlet;
  final String customer;
  final String subCustomer;
  final String orderType;
  final String paymentMethod;
  final String total;
  final String status;
  final String cashier;
  final String gatewayRef;
  final String settledTime;
  final String specialNote;
  final String subtotal;
  final String pb1;
  final List<OrderItemDetail> items;

  const TransactionRecord({
    required this.id,
    required this.terminalInfo,
    required this.time,
    required this.outlet,
    required this.customer,
    required this.subCustomer,
    required this.orderType,
    required this.paymentMethod,
    required this.total,
    required this.status,
    this.cashier = 'Bambang I. (KSR-01)',
    this.gatewayRef = 'NMD-984320914820',
    this.settledTime = '24 Okt 2023, 21:33:12 WIB',
    this.specialNote = 'Kuah bakmie dipisah, sambal lapak jajan ekstra satu porsi.',
    this.subtotal = 'Rp 81.000',
    this.pb1 = 'Rp 8.100',
    this.items = const [],
  });
}

class TopMenuItem {
  final int rank;
  final String name;
  final String subtitle;
  final String revenue;
  final String growth;
  final bool isPositiveHighlight;

  const TopMenuItem({
    required this.rank,
    required this.name,
    required this.subtitle,
    required this.revenue,
    required this.growth,
    this.isPositiveHighlight = true,
  });
}
