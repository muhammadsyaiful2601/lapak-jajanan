/// Model transaksi kasir POS.
///
/// Satu model dipakai untuk transaksi lokal (hasil checkout POS) maupun
/// transaksi yang dibaca dari tabel `orders` Supabase, sehingga halaman
/// riwayat, detail, dan struk memakai bentuk data yang sama.
library;

import 'pos_models.dart' show rp;

enum PosPaymentMethod {
  tunai,
  qris,
  transfer,
  debit;

  String get label => switch (this) {
        PosPaymentMethod.tunai => 'Tunai',
        PosPaymentMethod.qris => 'QRIS',
        PosPaymentMethod.transfer => 'Transfer',
        PosPaymentMethod.debit => 'Debit',
      };

  static PosPaymentMethod fromCode(String? code) {
    switch ((code ?? '').toUpperCase()) {
      case 'CASH':
      case 'TUNAI':
        return PosPaymentMethod.tunai;
      case 'QRIS':
        return PosPaymentMethod.qris;
      case 'TRANSFER':
        return PosPaymentMethod.transfer;
      case 'DEBIT':
        return PosPaymentMethod.debit;
      default:
        return PosPaymentMethod.tunai;
    }
  }
}

enum PosTransactionStatus {
  lunas,
  tertunda,
  dibatalkan,
  refund;

  String get label => switch (this) {
        PosTransactionStatus.lunas => 'Lunas',
        PosTransactionStatus.tertunda => 'Tertunda',
        PosTransactionStatus.dibatalkan => 'Dibatalkan',
        PosTransactionStatus.refund => 'Refund',
      };

  /// Hanya transaksi lunas yang dihitung sebagai omzet.
  bool get isRevenue => this == PosTransactionStatus.lunas;
}

enum PosOrderType {
  dineIn,
  takeaway,
  delivery,
  pickup;

  String get label => switch (this) {
        PosOrderType.dineIn => 'Dine-in',
        PosOrderType.takeaway => 'Takeaway',
        PosOrderType.delivery => 'Delivery',
        PosOrderType.pickup => 'Pickup',
      };

  static PosOrderType fromCode(String? code, {bool posWalkIn = false}) {
    switch ((code ?? '').toUpperCase()) {
      case 'DELIVERY':
        return PosOrderType.delivery;
      case 'DINE_IN':
      case 'DINEIN':
        return PosOrderType.dineIn;
      case 'PICKUP':
        return posWalkIn ? PosOrderType.takeaway : PosOrderType.pickup;
      case 'TAKEAWAY':
        return PosOrderType.takeaway;
      default:
        return posWalkIn ? PosOrderType.takeaway : PosOrderType.pickup;
    }
  }
}

enum PosTransactionSource {
  pos,
  web;

  String get label => switch (this) {
        PosTransactionSource.pos => 'Kasir POS',
        PosTransactionSource.web => 'Web QR',
      };

  static PosTransactionSource fromCode(String? code) {
    return (code ?? '').toUpperCase() == 'WEB_QR'
        ? PosTransactionSource.web
        : PosTransactionSource.pos;
  }
}

class PosTransactionItem {
  const PosTransactionItem({
    required this.name,
    this.variant = '',
    this.note = '',
    required this.qty,
    required this.unitPrice,
    required this.subtotal,
  });

  final String name;
  final String variant;
  final String note;
  final int qty;
  final int unitPrice;
  final int subtotal;

  Map<String, dynamic> toJson() => {
        'name': name,
        'variant': variant,
        'note': note,
        'qty': qty,
        'unitPrice': unitPrice,
        'subtotal': subtotal,
      };

  factory PosTransactionItem.fromJson(Map<String, dynamic> json) {
    return PosTransactionItem(
      name: (json['name'] ?? 'Item').toString(),
      variant: (json['variant'] ?? '').toString(),
      note: (json['note'] ?? '').toString(),
      qty: intValue(json['qty'], fallback: 1),
      unitPrice: intValue(json['unitPrice']),
      subtotal: intValue(json['subtotal']),
    );
  }
}

class PosTransaction {
  const PosTransaction({
    required this.id,
    required this.invoiceNo,
    required this.createdAt,
    required this.cashierName,
    required this.customerName,
    required this.paymentMethod,
    required this.status,
    required this.orderType,
    required this.source,
    required this.items,
    required this.subtotal,
    this.discount = 0,
    this.tax = 0,
    this.shippingFee = 0,
    required this.total,
    this.cashReceived = 0,
    this.cashChange = 0,
    this.note = '',
    this.isRemote = false,
    this.locationName = 'Lokasi Utama',
  });

  final String id;
  final String invoiceNo;
  final DateTime createdAt;
  final String cashierName;
  final String customerName;
  final PosPaymentMethod paymentMethod;
  final PosTransactionStatus status;
  final PosOrderType orderType;
  final PosTransactionSource source;
  final List<PosTransactionItem> items;
  final int subtotal;
  final int discount;
  final int tax;
  final int shippingFee;
  final int total;
  final int cashReceived;
  final int cashChange;
  final String note;

  /// `true` bila data berasal dari Supabase dan tidak bisa diubah dari POS.
  final bool isRemote;
  final String locationName;

  int get itemCount => items.fold(0, (sum, item) => sum + item.qty);

  int get computedTotal => subtotal - discount + tax + shippingFee;

  bool get isRevenue => status.isRevenue;

  PosTransaction copyWith({
    String? cashierName,
    String? customerName,
    PosTransactionStatus? status,
    String? note,
  }) {
    return PosTransaction(
      id: id,
      invoiceNo: invoiceNo,
      createdAt: createdAt,
      cashierName: cashierName ?? this.cashierName,
      customerName: customerName ?? this.customerName,
      paymentMethod: paymentMethod,
      status: status ?? this.status,
      orderType: orderType,
      source: source,
      items: items,
      subtotal: subtotal,
      discount: discount,
      tax: tax,
      shippingFee: shippingFee,
      total: total,
      cashReceived: cashReceived,
      cashChange: cashChange,
      note: note ?? this.note,
      isRemote: isRemote,
      locationName: locationName,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'invoiceNo': invoiceNo,
        'createdAt': createdAt.toIso8601String(),
        'cashierName': cashierName,
        'customerName': customerName,
        'paymentMethod': paymentMethod.name,
        'status': status.name,
        'orderType': orderType.name,
        'source': source.name,
        'items': items.map((item) => item.toJson()).toList(),
        'subtotal': subtotal,
        'discount': discount,
        'tax': tax,
        'shippingFee': shippingFee,
        'total': total,
        'cashReceived': cashReceived,
        'cashChange': cashChange,
        'note': note,
        'isRemote': isRemote,
        'locationName': locationName,
      };

  factory PosTransaction.fromJson(Map<String, dynamic> json) {
    final items = (json['items'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((item) => PosTransactionItem.fromJson(
              Map<String, dynamic>.from(item),
            ))
        .toList();

    return PosTransaction(
      id: (json['id'] ?? '').toString(),
      invoiceNo: (json['invoiceNo'] ?? '').toString(),
      createdAt:
          DateTime.tryParse((json['createdAt'] ?? '').toString())?.toLocal() ??
              DateTime.now(),
      cashierName: (json['cashierName'] ?? 'Kasir POS').toString(),
      customerName: (json['customerName'] ?? '').toString(),
      paymentMethod: _enumByName(
        PosPaymentMethod.values,
        json['paymentMethod'],
        PosPaymentMethod.tunai,
      ),
      status: _enumByName(
        PosTransactionStatus.values,
        json['status'],
        PosTransactionStatus.lunas,
      ),
      orderType: _enumByName(
        PosOrderType.values,
        json['orderType'],
        PosOrderType.takeaway,
      ),
      source: _enumByName(
        PosTransactionSource.values,
        json['source'],
        PosTransactionSource.pos,
      ),
      items: items,
      subtotal: intValue(json['subtotal']),
      discount: intValue(json['discount']),
      tax: intValue(json['tax']),
      shippingFee: intValue(json['shippingFee']),
      total: intValue(json['total']),
      cashReceived: intValue(json['cashReceived']),
      cashChange: intValue(json['cashChange']),
      note: (json['note'] ?? '').toString(),
      isRemote: json['isRemote'] == true,
      locationName: (json['locationName'] ?? 'Lokasi Utama').toString(),
    );
  }
}

T _enumByName<T extends Enum>(List<T> values, dynamic raw, T fallback) {
  final name = (raw ?? '').toString();
  for (final value in values) {
    if (value.name == name) return value;
  }
  return fallback;
}

int intValue(dynamic raw, {int fallback = 0}) {
  if (raw is int) return raw;
  if (raw is num) return raw.round();
  if (raw is String) return int.tryParse(raw) ?? fallback;
  return fallback;
}

String twoDigits(int value) => value.toString().padLeft(2, '0');

String formatTransactionDate(DateTime date) =>
    '${twoDigits(date.day)}/${twoDigits(date.month)}/${date.year}';

String formatTransactionTime(DateTime date) =>
    '${twoDigits(date.hour)}:${twoDigits(date.minute)}';

String formatTransactionDateTime(DateTime date) =>
    '${formatTransactionDate(date)} ${formatTransactionTime(date)}';

const _monthNames = [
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

String formatTransactionDateLong(DateTime date) =>
    '${twoDigits(date.day)} ${_monthNames[date.month - 1]} ${date.year}';

/// Data contoh supaya halaman riwayat langsung bisa dicoba tanpa Supabase.
List<PosTransaction> buildDemoPosTransactions({DateTime? now}) {
  final today = now ?? DateTime.now();
  DateTime at(int daysAgo, int hour, int minute) {
    final day = DateTime(today.year, today.month, today.day)
        .subtract(Duration(days: daysAgo));
    return DateTime(day.year, day.month, day.day, hour, minute);
  }

  PosTransaction demo({
    required int index,
    required DateTime createdAt,
    required String cashier,
    required String customer,
    required PosPaymentMethod method,
    required PosTransactionStatus status,
    required PosOrderType orderType,
    required PosTransactionSource source,
    required List<PosTransactionItem> items,
    int discount = 0,
    int shipping = 0,
    int cashReceived = 0,
    int cashChange = 0,
    String note = '',
  }) {
    final subtotal = items.fold(0, (sum, item) => sum + item.subtotal);
    final tax = ((subtotal - discount).clamp(0, 1 << 31) * 0.1).round();
    final total = subtotal - discount + tax + shipping;
    return PosTransaction(
      id: 'demo-$index',
      invoiceNo: source == PosTransactionSource.web
          ? '#TKT-${100 + index}'
          : '#POS-${(40 + index).toString().padLeft(4, '0')}',
      createdAt: createdAt,
      cashierName: cashier,
      customerName: customer,
      paymentMethod: method,
      status: status,
      orderType: orderType,
      source: source,
      items: items,
      subtotal: subtotal,
      discount: discount,
      tax: tax,
      shippingFee: shipping,
      total: total,
      cashReceived: cashReceived == 0 ? total : cashReceived,
      cashChange: cashChange,
      note: note,
      isRemote: source == PosTransactionSource.web,
    );
  }

  PosTransactionItem item(
    String name,
    int qty,
    int unitPrice, {
    String variant = '',
    String note = '',
  }) {
    return PosTransactionItem(
      name: name,
      variant: variant,
      note: note,
      qty: qty,
      unitPrice: unitPrice,
      subtotal: qty * unitPrice,
    );
  }

  return [
    demo(
      index: 1,
      createdAt: at(0, 11, 42),
      cashier: 'Bambang Irawan',
      customer: 'Pelanggan Dine-in',
      method: PosPaymentMethod.tunai,
      status: PosTransactionStatus.lunas,
      orderType: PosOrderType.dineIn,
      source: PosTransactionSource.pos,
      items: [
        item(
          'Dimsum Mentai',
          2,
          23000,
          variant: 'Ekstra Saus Mentai',
          note: 'Saus dipisah',
        ),
        item('Es Teh Manis Jasmine', 2, 5000),
      ],
      cashReceived: 100000,
      cashChange: 43000,
    ),
    demo(
      index: 2,
      createdAt: at(0, 12, 15),
      cashier: 'Bambang Irawan',
      customer: 'Pelanggan Takeaway',
      method: PosPaymentMethod.qris,
      status: PosTransactionStatus.lunas,
      orderType: PosOrderType.takeaway,
      source: PosTransactionSource.pos,
      items: [
        item('Es Kopi Susu Aren', 2, 18000),
        item('Keripik Pisang', 1, 10000),
      ],
    ),
    demo(
      index: 3,
      createdAt: at(0, 13, 5),
      cashier: 'Siti Aminah',
      customer: 'Rizky Ramadhan',
      method: PosPaymentMethod.transfer,
      status: PosTransactionStatus.lunas,
      orderType: PosOrderType.takeaway,
      source: PosTransactionSource.pos,
      items: [
        item(
          'Bakmie Spesial Komplit',
          1,
          32000,
          variant: 'Taburan Keju Mozzarella',
        ),
        item('Telur Gulung Original', 2, 10000),
      ],
      discount: 2000,
      note: 'Transfer BCA, mohon dicek mutasi.',
    ),
    demo(
      index: 4,
      createdAt: at(0, 14, 20),
      cashier: 'Siti Aminah',
      customer: 'Pelanggan Dine-in',
      method: PosPaymentMethod.debit,
      status: PosTransactionStatus.lunas,
      orderType: PosOrderType.dineIn,
      source: PosTransactionSource.pos,
      items: [
        item('Telur Gulung Mozza', 3, 14000, note: 'Tanpa bumbu balado'),
        item('Dimsum Mentai', 1, 24000, variant: 'Keju Mozzarella'),
      ],
      discount: 3000,
    ),
    demo(
      index: 5,
      createdAt: at(0, 15, 10),
      cashier: 'Bambang Irawan',
      customer: 'Pelanggan Takeaway',
      method: PosPaymentMethod.tunai,
      status: PosTransactionStatus.dibatalkan,
      orderType: PosOrderType.takeaway,
      source: PosTransactionSource.pos,
      items: [
        item('Dimsum Mentai', 1, 20000),
        item('Es Kopi Susu Aren', 1, 18000),
      ],
      note: 'Dibatalkan karena pelanggan salah pesan.',
    ),
    demo(
      index: 6,
      createdAt: at(0, 15, 45),
      cashier: 'Bambang Irawan',
      customer: 'Pelanggan Takeaway',
      method: PosPaymentMethod.qris,
      status: PosTransactionStatus.refund,
      orderType: PosOrderType.takeaway,
      source: PosTransactionSource.pos,
      items: [item('Es Teh Manis Jasmine', 3, 5000)],
      note: 'Refund penuh via QRIS.',
    ),
    demo(
      index: 7,
      createdAt: at(1, 18, 10),
      cashier: 'Bambang Irawan',
      customer: 'Pelanggan Dine-in',
      method: PosPaymentMethod.tunai,
      status: PosTransactionStatus.lunas,
      orderType: PosOrderType.dineIn,
      source: PosTransactionSource.pos,
      items: [
        item('Bakmie Spesial Komplit', 2, 28000),
        item('Es Teh Manis Jasmine', 2, 5000),
      ],
      cashReceived: 100000,
      cashChange: 34000,
    ),
    demo(
      index: 8,
      createdAt: at(1, 19, 25),
      cashier: 'Siti Aminah',
      customer: 'Pelanggan Takeaway',
      method: PosPaymentMethod.qris,
      status: PosTransactionStatus.lunas,
      orderType: PosOrderType.takeaway,
      source: PosTransactionSource.pos,
      items: [item('Telur Gulung Original', 4, 10000)],
    ),
    demo(
      index: 9,
      createdAt: at(2, 20, 0),
      cashier: 'Siti Aminah',
      customer: 'Pelanggan Dine-in',
      method: PosPaymentMethod.transfer,
      status: PosTransactionStatus.lunas,
      orderType: PosOrderType.dineIn,
      source: PosTransactionSource.pos,
      items: [
        item('Dimsum Mentai', 3, 20000),
        item('Es Kopi Susu Aren', 1, 18000),
      ],
    ),
    demo(
      index: 10,
      createdAt: at(1, 16, 30),
      cashier: 'Pesanan Online',
      customer: 'Rizky Ramadhan',
      method: PosPaymentMethod.qris,
      status: PosTransactionStatus.lunas,
      orderType: PosOrderType.delivery,
      source: PosTransactionSource.web,
      items: [
        item('Dimsum Mentai', 2, 20000),
        item('Es Kopi Susu Aren', 1, 18000),
      ],
      shipping: 10000,
    ),
    demo(
      index: 11,
      createdAt: at(0, 16, 20),
      cashier: 'Pesanan Online',
      customer: 'Sari Wulandari',
      method: PosPaymentMethod.tunai,
      status: PosTransactionStatus.tertunda,
      orderType: PosOrderType.pickup,
      source: PosTransactionSource.web,
      items: [
        item('Telur Gulung Mozza', 2, 14000),
        item('Es Teh Manis Jasmine', 1, 5000),
      ],
      note: 'Belum dibayar, menunggu konfirmasi kasir.',
    ),
    demo(
      index: 12,
      createdAt: at(2, 12, 5),
      cashier: 'Pesanan Online',
      customer: 'Dewi Lestari',
      method: PosPaymentMethod.qris,
      status: PosTransactionStatus.dibatalkan,
      orderType: PosOrderType.delivery,
      source: PosTransactionSource.web,
      items: [item('Bakmie Spesial Komplit', 1, 28000)],
      shipping: 8000,
      note: 'Dibatalkan karena di luar jangkauan ojek.',
    ),
  ];
}

String transactionTotalLabel(PosTransaction transaction) => rp(transaction.total);
