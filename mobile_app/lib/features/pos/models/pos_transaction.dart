/// Model transaksi kasir POS.
///
/// Satu model dipakai untuk transaksi lokal (hasil checkout POS) maupun
/// transaksi yang dibaca dari tabel `orders` Supabase, sehingga halaman
/// riwayat, detail, dan struk memakai bentuk data yang sama.
library;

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
    this.menuId,
  });

  final String name;
  final String variant;
  final String note;
  final int qty;
  final int unitPrice;
  final int subtotal;

  /// ID `public.menus` bila item berasal dari katalog Supabase.
  final String? menuId;

  Map<String, dynamic> toJson() => {
    'name': name,
    'variant': variant,
    'note': note,
    'qty': qty,
    'unitPrice': unitPrice,
    'subtotal': subtotal,
    'menuId': menuId,
  };

  factory PosTransactionItem.fromJson(Map<String, dynamic> json) {
    return PosTransactionItem(
      name: (json['name'] ?? 'Item').toString(),
      variant: (json['variant'] ?? '').toString(),
      note: (json['note'] ?? '').toString(),
      qty: intValue(json['qty'], fallback: 1),
      unitPrice: intValue(json['unitPrice']),
      subtotal: intValue(json['subtotal']),
      menuId: json['menuId']?.toString(),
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
    this.remoteTicketCode,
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

  /// Kode tiket Supabase untuk transaksi lokal yang sudah tersinkron.
  /// Dipakai agar riwayat lokal & remote tidak tampil ganda.
  final String? remoteTicketCode;

  int get itemCount => items.fold(0, (sum, item) => sum + item.qty);

  int get computedTotal => subtotal - discount + tax + shippingFee;

  bool get isRevenue => status.isRevenue;

  PosTransaction copyWith({
    String? cashierName,
    String? customerName,
    PosTransactionStatus? status,
    String? note,
    String? remoteTicketCode,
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
      remoteTicketCode: remoteTicketCode ?? this.remoteTicketCode,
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
    'remoteTicketCode': remoteTicketCode,
  };

  factory PosTransaction.fromJson(Map<String, dynamic> json) {
    final items = (json['items'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map(
          (item) =>
              PosTransactionItem.fromJson(Map<String, dynamic>.from(item)),
        )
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
      remoteTicketCode: json['remoteTicketCode']?.toString(),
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
