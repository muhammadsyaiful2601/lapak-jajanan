import 'ojek_driver_model.dart';

/// Status pesanan sesuai `orders.order_status` (FR-A07, FR-P08).
///
/// Alur normal: [menungguKonfirmasi] → [diproses] → [diantar] → [selesai].
/// Status [diantar] hanya dipakai untuk pesanan bertipe DELIVERY.
enum OrderStatus {
  menungguKonfirmasi('MENUNGGU_KONFIRMASI', 'Menunggu Konfirmasi'),
  diproses('DIPROSES', 'Diproses'),
  diantar('DIANTAR', 'Diantar'),
  selesai('SELESAI', 'Selesai');

  const OrderStatus(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static OrderStatus fromDb(Object? value) {
    final raw = value?.toString();
    return OrderStatus.values.firstWhere(
      (status) => status.dbValue == raw,
      orElse: () => OrderStatus.menungguKonfirmasi,
    );
  }

  int get step => index;

  OrderStatus? get next =>
      index < OrderStatus.values.length - 1 ? OrderStatus.values[index + 1] : null;

  bool get isFinished => this == OrderStatus.selesai;
}

/// Jenis pemenuhan pesanan: diantar atau diambil sendiri.
enum OrderType {
  delivery('DELIVERY', 'Delivery'),
  pickup('PICKUP', 'Pickup');

  const OrderType(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static OrderType fromDb(Object? value) {
    return OrderType.values.firstWhere(
      (type) => type.dbValue == value?.toString(),
      orElse: () => OrderType.delivery,
    );
  }
}

/// Kanal asal pesanan: web pelanggan atau kasir walk-in.
enum OrderSource {
  webQr('WEB_QR', 'Web QR'),
  posWalkin('POS_WALKIN', 'Kasir Walk-In');

  const OrderSource(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static OrderSource fromDb(Object? value) {
    return OrderSource.values.firstWhere(
      (source) => source.dbValue == value?.toString(),
      orElse: () => OrderSource.webQr,
    );
  }
}

enum PaymentMethod {
  cash('CASH', 'Cash'),
  qris('QRIS', 'QRIS');

  const PaymentMethod(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static PaymentMethod fromDb(Object? value) {
    return PaymentMethod.values.firstWhere(
      (method) => method.dbValue == value?.toString(),
      orElse: () => PaymentMethod.cash,
    );
  }
}

enum PaymentStatus {
  pending('PENDING', 'Belum Dibayar'),
  paid('PAID', 'Lunas');

  const PaymentStatus(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static PaymentStatus fromDb(Object? value) {
    return PaymentStatus.values.firstWhere(
      (status) => status.dbValue == value?.toString(),
      orElse: () => PaymentStatus.pending,
    );
  }
}

/// Model data untuk tabel `orders` beserta relasi opsional
/// `ojek_drivers` dan `order_items`.
class OrderModel {
  const OrderModel({
    required this.id,
    required this.ticketCode,
    this.locationId,
    this.ojekId,
    required this.orderSource,
    required this.orderType,
    required this.customerName,
    this.customerWhatsapp,
    this.deliveryAddress,
    this.deliveryLat,
    this.deliveryLng,
    this.shippingFee = 0,
    required this.paymentMethod,
    this.paymentStatus = PaymentStatus.pending,
    this.orderStatus = OrderStatus.menungguKonfirmasi,
    required this.subtotalAmount,
    required this.totalAmount,
    this.cashReceived = 0,
    this.cashChange = 0,
    this.waReceiptSent = false,
    required this.createdAt,
    this.confirmedAt,
    this.processedAt,
    this.deliveredAt,
    this.completedAt,
    this.updatedAt,
    this.ojek,
    this.items = const [],
    this.paymentProofUrl,
  });

  final String id;
  final String ticketCode;
  final String? locationId;
  final String? ojekId;
  final OrderSource orderSource;
  final OrderType orderType;
  final String customerName;
  final String? customerWhatsapp;
  final String? deliveryAddress;
  final double? deliveryLat;
  final double? deliveryLng;
  final double shippingFee;
  final PaymentMethod paymentMethod;
  final PaymentStatus paymentStatus;
  final OrderStatus orderStatus;

  /// Pendapatan produk & topping (di luar ongkir).
  final double subtotalAmount;

  /// `subtotalAmount + shippingFee`.
  final double totalAmount;

  final double cashReceived;
  final double cashChange;
  final bool waReceiptSent;
  final DateTime createdAt;
  final DateTime? confirmedAt;
  final DateTime? processedAt;
  final DateTime? deliveredAt;
  final DateTime? completedAt;
  final DateTime? updatedAt;

  /// Relasi ojek langganan (bila pesanan Delivery sudah didispatch).
  final OjekDriverModel? ojek;

  /// Detail item pesanan (bila diambil dengan `select('*, order_items(*)')`).
  final List<OrderItemModel> items;

  /// URL bukti transfer pembayaran QRIS (diunggah pelanggan).
  final String? paymentProofUrl;

  bool get isDelivery => orderType == OrderType.delivery;
  bool get isPaid => paymentStatus == PaymentStatus.paid;
  bool get hasOjek => ojek != null;

  /// Link Google Maps dari titik GPS pelanggan.
  String? get mapsUrl {
    if (deliveryLat == null || deliveryLng == null) return null;
    return 'https://www.google.com/maps?q=$deliveryLat,$deliveryLng';
  }

  /// Tanggal pencapaian tiap tahap, dipakai halaman tracking.
  DateTime? timestampFor(OrderStatus status) {
    switch (status) {
      case OrderStatus.menungguKonfirmasi:
        return createdAt;
      case OrderStatus.diproses:
        return processedAt ?? confirmedAt;
      case OrderStatus.diantar:
        return deliveredAt ?? processedAt;
      case OrderStatus.selesai:
        return completedAt ?? deliveredAt;
    }
  }

  factory OrderModel.fromMap(Map<String, dynamic> map) {
    final rawOjek = map['ojek_drivers'] ?? map['ojek'];
    final rawItems = map['order_items'] ?? map['items'];
    final createdAt = _asDateTime(map['created_at']) ?? DateTime.now();

    return OrderModel(
      id: map['id'] as String,
      ticketCode: (map['ticket_code'] as String?) ?? '',
      locationId: map['location_id'] as String?,
      ojekId: map['ojek_id'] as String?,
      orderSource: OrderSource.fromDb(map['order_source']),
      orderType: OrderType.fromDb(map['order_type']),
      customerName: (map['customer_name'] as String?) ?? '',
      customerWhatsapp: map['customer_whatsapp'] as String?,
      deliveryAddress: map['delivery_address'] as String?,
      deliveryLat: _asNullableDouble(map['delivery_lat']),
      deliveryLng: _asNullableDouble(map['delivery_lng']),
      shippingFee: _asDouble(map['shipping_fee']),
      paymentMethod: PaymentMethod.fromDb(map['payment_method']),
      paymentStatus: PaymentStatus.fromDb(map['payment_status']),
      orderStatus: OrderStatus.fromDb(map['order_status']),
      subtotalAmount: _asDouble(map['subtotal_amount']),
      totalAmount: _asDouble(map['total_amount']),
      cashReceived: _asDouble(map['cash_received']),
      cashChange: _asDouble(map['cash_change']),
      waReceiptSent: _asBool(map['wa_receipt_sent']),
      createdAt: createdAt,
      confirmedAt: _asDateTime(map['confirmed_at']),
      processedAt: _asDateTime(map['processed_at']),
      deliveredAt: _asDateTime(map['delivered_at']),
      completedAt: _asDateTime(map['completed_at']),
      updatedAt: _asDateTime(map['updated_at']),
      ojek: rawOjek is Map
          ? OjekDriverModel.fromMap(Map<String, dynamic>.from(rawOjek))
          : null,
      items: rawItems is List
          ? rawItems
                .whereType<Map>()
                .map((item) => OrderItemModel.fromMap(
                      Map<String, dynamic>.from(item),
                    ))
                .toList(growable: false)
          : const [],
      paymentProofUrl: map['payment_proof_url'] as String?,
    );
  }

  /// Payload INSERT untuk tabel `orders`.
  Map<String, dynamic> toInsertMap() {
    return {
      'ticket_code': ticketCode,
      'location_id': locationId,
      'ojek_id': ojekId,
      'order_source': orderSource.dbValue,
      'order_type': orderType.dbValue,
      'customer_name': customerName,
      'customer_whatsapp': customerWhatsapp,
      'delivery_address': deliveryAddress,
      'delivery_lat': deliveryLat,
      'delivery_lng': deliveryLng,
      'shipping_fee': shippingFee,
      'payment_method': paymentMethod.dbValue,
      'payment_status': paymentStatus.dbValue,
      'order_status': orderStatus.dbValue,
      'subtotal_amount': subtotalAmount,
      'total_amount': totalAmount,
      'cash_received': cashReceived,
      'cash_change': cashChange,
      'wa_receipt_sent': waReceiptSent,
    };
  }

  OrderModel copyWith({
    String? id,
    String? ticketCode,
    String? locationId,
    String? ojekId,
    OrderSource? orderSource,
    OrderType? orderType,
    String? customerName,
    String? customerWhatsapp,
    String? deliveryAddress,
    double? deliveryLat,
    double? deliveryLng,
    double? shippingFee,
    PaymentMethod? paymentMethod,
    PaymentStatus? paymentStatus,
    OrderStatus? orderStatus,
    double? subtotalAmount,
    double? totalAmount,
    double? cashReceived,
    double? cashChange,
    bool? waReceiptSent,
    DateTime? createdAt,
    DateTime? confirmedAt,
    DateTime? processedAt,
    DateTime? deliveredAt,
    DateTime? completedAt,
    DateTime? updatedAt,
    OjekDriverModel? ojek,
    List<OrderItemModel>? items,
    String? paymentProofUrl,
  }) {
    return OrderModel(
      id: id ?? this.id,
      ticketCode: ticketCode ?? this.ticketCode,
      locationId: locationId ?? this.locationId,
      ojekId: ojekId ?? this.ojekId,
      orderSource: orderSource ?? this.orderSource,
      orderType: orderType ?? this.orderType,
      customerName: customerName ?? this.customerName,
      customerWhatsapp: customerWhatsapp ?? this.customerWhatsapp,
      deliveryAddress: deliveryAddress ?? this.deliveryAddress,
      deliveryLat: deliveryLat ?? this.deliveryLat,
      deliveryLng: deliveryLng ?? this.deliveryLng,
      shippingFee: shippingFee ?? this.shippingFee,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      orderStatus: orderStatus ?? this.orderStatus,
      subtotalAmount: subtotalAmount ?? this.subtotalAmount,
      totalAmount: totalAmount ?? this.totalAmount,
      cashReceived: cashReceived ?? this.cashReceived,
      cashChange: cashChange ?? this.cashChange,
      waReceiptSent: waReceiptSent ?? this.waReceiptSent,
      createdAt: createdAt ?? this.createdAt,
      confirmedAt: confirmedAt ?? this.confirmedAt,
      processedAt: processedAt ?? this.processedAt,
      deliveredAt: deliveredAt ?? this.deliveredAt,
      completedAt: completedAt ?? this.completedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      ojek: ojek ?? this.ojek,
      items: items ?? this.items,
      paymentProofUrl: paymentProofUrl ?? this.paymentProofUrl,
    );
  }

  @override
  String toString() => 'OrderModel($ticketCode, ${orderStatus.dbValue})';
}

/// Model untuk tabel `order_items`.
class OrderItemModel {
  const OrderItemModel({
    required this.id,
    required this.orderId,
    this.menuId,
    required this.menuName,
    this.selectedToppings = const [],
    required this.quantity,
    required this.unitPrice,
    required this.subtotal,
    this.itemNote,
  });

  final String id;
  final String orderId;
  final String? menuId;
  final String menuName;
  final List<String> selectedToppings;
  final int quantity;
  final double unitPrice;
  final double subtotal;
  final String? itemNote;

  String get toppingsLabel =>
      selectedToppings.isEmpty ? '' : selectedToppings.join(', ');

  factory OrderItemModel.fromMap(Map<String, dynamic> map) {
    return OrderItemModel(
      id: (map['id'] as String?) ?? '',
      orderId: (map['order_id'] as String?) ?? '',
      menuId: map['menu_id'] as String?,
      menuName: (map['menu_name'] as String?) ?? '',
      selectedToppings: _readToppings(map['selected_toppings']),
      quantity: _asInt(map['quantity']),
      unitPrice: _asDouble(map['unit_price']),
      subtotal: _asDouble(map['subtotal']),
      itemNote: map['item_note'] as String?,
    );
  }

  Map<String, dynamic> toInsertMap() {
    return {
      'order_id': orderId,
      'menu_id': menuId,
      'menu_name': menuName,
      'selected_toppings': selectedToppings,
      'quantity': quantity,
      'unit_price': unitPrice,
      'subtotal': subtotal,
      'item_note': itemNote,
    };
  }

  @override
  String toString() => 'OrderItemModel($quantity x $menuName)';
}

List<String> _readToppings(Object? value) {
  if (value is List) {
    return value.map((item) {
      if (item is String) return item;
      if (item is Map) {
        return (item['name'] ?? item['topping_name'] ?? '').toString();
      }
      return item.toString();
    }).where((item) => item.isNotEmpty).toList(growable: false);
  }
  if (value is String && value.isNotEmpty) {
    return [value];
  }
  return const [];
}

bool _asBool(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) return value.toLowerCase() == 'true';
  return false;
}

double _asDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

double? _asNullableDouble(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

int _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

DateTime? _asDateTime(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  return DateTime.tryParse(value.toString());
}
