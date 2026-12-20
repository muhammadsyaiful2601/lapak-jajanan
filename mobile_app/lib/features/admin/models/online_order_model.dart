enum OnlineOrderStatus {
  menungguKonfirmasi,
  diproses,
  diantar,
  selesai,
  ditolak,
}

extension OnlineOrderStatusLabel on OnlineOrderStatus {
  String get label => switch (this) {
    OnlineOrderStatus.menungguKonfirmasi => 'Menunggu Konfirmasi',
    OnlineOrderStatus.diproses => 'Diproses Dapur',
    OnlineOrderStatus.diantar => 'Diantar Kurir',
    OnlineOrderStatus.selesai => 'Selesai',
    OnlineOrderStatus.ditolak => 'Ditolak / Dibatalkan',
  };
}

enum OnlineOrderType { delivery, pickup }

extension OnlineOrderTypeLabel on OnlineOrderType {
  String get label => switch (this) {
    OnlineOrderType.delivery => 'Delivery',
    OnlineOrderType.pickup => 'Pickup',
  };
}

enum OnlinePaymentMethod { qris, cash }

enum OnlinePaymentStatus { lunas, kasir }

class StatusTimestamp {
  const StatusTimestamp({
    required this.createdAt,
    this.confirmedAt,
    this.processedAt,
    this.deliveredAt,
    this.completedAt,
    this.rejectedAt,
  });

  final DateTime createdAt;
  final DateTime? confirmedAt;
  final DateTime? processedAt;
  final DateTime? deliveredAt;
  final DateTime? completedAt;
  final DateTime? rejectedAt;

  StatusTimestamp recordTransition(OnlineOrderStatus status, DateTime at) {
    return switch (status) {
      OnlineOrderStatus.menungguKonfirmasi => this,
      OnlineOrderStatus.diproses => StatusTimestamp(
        createdAt: createdAt,
        confirmedAt: at,
        processedAt: at,
        deliveredAt: deliveredAt,
        completedAt: completedAt,
        rejectedAt: rejectedAt,
      ),
      OnlineOrderStatus.diantar => StatusTimestamp(
        createdAt: createdAt,
        confirmedAt: confirmedAt,
        processedAt: processedAt,
        deliveredAt: at,
        completedAt: completedAt,
        rejectedAt: rejectedAt,
      ),
      OnlineOrderStatus.selesai => StatusTimestamp(
        createdAt: createdAt,
        confirmedAt: confirmedAt,
        processedAt: processedAt,
        deliveredAt: deliveredAt,
        completedAt: at,
        rejectedAt: rejectedAt,
      ),
      OnlineOrderStatus.ditolak => StatusTimestamp(
        createdAt: createdAt,
        confirmedAt: confirmedAt,
        processedAt: processedAt,
        deliveredAt: deliveredAt,
        completedAt: completedAt,
        rejectedAt: at,
      ),
    };
  }
}

class OnlineOrderItem {
  const OnlineOrderItem({
    required this.name,
    required this.quantity,
    required this.unitPrice,
    this.variations = const [],
    this.toppings = const [],
    this.kitchenNote,
  }) : assert(quantity > 0),
       assert(unitPrice >= 0);

  final String name;
  final int quantity;
  final int unitPrice;
  final List<String> variations;
  final List<String> toppings;
  final String? kitchenNote;

  int get totalPrice => quantity * unitPrice;

  factory OnlineOrderItem.fromMap(Map<String, dynamic> map) {
    final rawToppings = map['selected_toppings'];
    if (rawToppings != null && rawToppings is! List) {
      throw const FormatException(
        'selected_toppings harus berupa daftar string.',
      );
    }
    final toppings = rawToppings == null
        ? const <String>[]
        : (rawToppings as List)
              .map((topping) {
                if (topping is! String) {
                  throw const FormatException(
                    'selected_toppings harus berupa daftar string.',
                  );
                }
                return topping;
              })
              .toList(growable: false);

    return OnlineOrderItem(
      name: _requiredString(map, 'menu_name'),
      quantity: _requiredInt(map, 'quantity'),
      unitPrice: _requiredInt(map, 'unit_price'),
      toppings: toppings,
      kitchenNote: map['item_note'] as String?,
    );
  }
}

class OnlineOrder {
  const OnlineOrder({
    this.id,
    required this.orderNumber,
    required this.customerName,
    required this.whatsappNumber,
    required this.type,
    required this.items,
    required this.subtotalMenu,
    required this.deliveryFee,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.status,
    required this.timestamps,
    this.pb1Amount,
    this.totalAmount,
    this.assignedDriverId,
    this.assignedAssignmentId,
    this.assignedAssignmentStatus,
    this.deliveryLatitude,
    this.deliveryLongitude,
    this.address,
    this.driverNote,
    this.distanceKm,
    this.estimatedDeliveryMinutes,
    this.rejectionReason,
  }) : assert(subtotalMenu >= 0),
       assert(deliveryFee >= 0);

  final String? id;
  final String orderNumber;
  final String customerName;
  final String whatsappNumber;
  final OnlineOrderType type;
  final String? address;
  final String? driverNote;
  final double? distanceKm;
  final int? estimatedDeliveryMinutes;
  final String? rejectionReason;
  final List<OnlineOrderItem> items;
  final int subtotalMenu;
  final int deliveryFee;
  final int? pb1Amount;
  final int? totalAmount;
  final String? assignedDriverId;
  final String? assignedAssignmentId;
  final String? assignedAssignmentStatus;
  final double? deliveryLatitude;
  final double? deliveryLongitude;
  final OnlinePaymentMethod paymentMethod;
  final OnlinePaymentStatus paymentStatus;
  final OnlineOrderStatus status;
  final StatusTimestamp timestamps;

  int get pb1 => pb1Amount ?? (subtotalMenu / 10).round();
  int get totalPayment => totalAmount ?? (subtotalMenu + deliveryFee + pb1);

  String get paymentLabel {
    final method = switch (paymentMethod) {
      OnlinePaymentMethod.qris => 'QRIS',
      OnlinePaymentMethod.cash => 'Cash',
    };
    final payment = switch (paymentStatus) {
      OnlinePaymentStatus.lunas => 'Lunas',
      OnlinePaymentStatus.kasir => 'Kasir',
    };
    return '$method • $payment';
  }

  String get currentStatusLabel =>
      type == OnlineOrderType.pickup && status == OnlineOrderStatus.diantar
      ? 'Siap Diambil'
      : status.label;

  bool canTransitionTo(OnlineOrderStatus nextStatus) {
    return switch (status) {
      OnlineOrderStatus.menungguKonfirmasi =>
        nextStatus == OnlineOrderStatus.diproses ||
            nextStatus == OnlineOrderStatus.ditolak,
      OnlineOrderStatus.diproses =>
        nextStatus == OnlineOrderStatus.diantar ||
            nextStatus == OnlineOrderStatus.ditolak,
      OnlineOrderStatus.diantar => nextStatus == OnlineOrderStatus.selesai,
      OnlineOrderStatus.selesai || OnlineOrderStatus.ditolak => false,
    };
  }

  OnlineOrder transitionTo(
    OnlineOrderStatus nextStatus, {
    DateTime? at,
    String? rejectionReason,
  }) {
    if (!canTransitionTo(nextStatus)) {
      throw StateError(
        'Transisi ${status.label} ke ${nextStatus.label} tidak valid.',
      );
    }
    final normalizedRejectionReason = rejectionReason?.trim();
    if (nextStatus == OnlineOrderStatus.ditolak &&
        (normalizedRejectionReason == null ||
            normalizedRejectionReason.isEmpty)) {
      throw ArgumentError.value(
        rejectionReason,
        'rejectionReason',
        'Alasan penolakan wajib diisi.',
      );
    }

    final changedAt = at ?? DateTime.now();
    if (changedAt.isBefore(timestamps.createdAt)) {
      throw ArgumentError.value(
        changedAt,
        'at',
        'Waktu transisi tidak boleh lebih awal dari waktu pesanan masuk.',
      );
    }

    return OnlineOrder(
      id: id,
      orderNumber: orderNumber,
      customerName: customerName,
      whatsappNumber: whatsappNumber,
      type: type,
      address: address,
      driverNote: driverNote,
      distanceKm: distanceKm,
      estimatedDeliveryMinutes: estimatedDeliveryMinutes,
      rejectionReason: nextStatus == OnlineOrderStatus.ditolak
          ? normalizedRejectionReason
          : this.rejectionReason,
      items: items,
      subtotalMenu: subtotalMenu,
      deliveryFee: deliveryFee,
      pb1Amount: pb1Amount,
      totalAmount: totalAmount,
      assignedDriverId: assignedDriverId,
      assignedAssignmentId: assignedAssignmentId,
      assignedAssignmentStatus: assignedAssignmentStatus,
      deliveryLatitude: deliveryLatitude,
      deliveryLongitude: deliveryLongitude,
      paymentMethod: paymentMethod,
      paymentStatus: paymentStatus,
      status: nextStatus,
      timestamps: timestamps.recordTransition(nextStatus, changedAt),
    );
  }

  OnlineOrder copyWith({
    String? id,
    String? assignedDriverId,
    String? assignedAssignmentId,
    String? assignedAssignmentStatus,
    bool clearAssignedDriver = false,
    bool clearAssignment = false,
    OnlineOrderStatus? status,
    StatusTimestamp? timestamps,
    String? rejectionReason,
  }) {
    return OnlineOrder(
      id: id ?? this.id,
      orderNumber: orderNumber,
      customerName: customerName,
      whatsappNumber: whatsappNumber,
      type: type,
      address: address,
      driverNote: driverNote,
      distanceKm: distanceKm,
      estimatedDeliveryMinutes: estimatedDeliveryMinutes,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      items: items,
      subtotalMenu: subtotalMenu,
      deliveryFee: deliveryFee,
      pb1Amount: pb1Amount,
      totalAmount: totalAmount,
      assignedDriverId: clearAssignedDriver
          ? null
          : (assignedDriverId ?? this.assignedDriverId),
      assignedAssignmentId: clearAssignment
          ? null
          : (assignedAssignmentId ?? this.assignedAssignmentId),
      assignedAssignmentStatus:
          assignedAssignmentStatus ?? this.assignedAssignmentStatus,
      deliveryLatitude: deliveryLatitude,
      deliveryLongitude: deliveryLongitude,
      paymentMethod: paymentMethod,
      paymentStatus: paymentStatus,
      status: status ?? this.status,
      timestamps: timestamps ?? this.timestamps,
    );
  }

  factory OnlineOrder.fromMap(Map<String, dynamic> map) {
    final rawItems = map['order_items'];
    if (rawItems is! List) {
      throw const FormatException('order_items harus berupa daftar.');
    }

    final rawAssignments = map['driver_assignments'];
    String? assignmentId;
    String? assignmentStatus;
    String? assignmentDriverId;
    if (rawAssignments is List) {
      for (final rawAssignment in rawAssignments) {
        if (rawAssignment is Map) {
          final status = rawAssignment['status'] as String?;
          if (status == 'PENDING' || status == 'ACCEPTED') {
            assignmentId = rawAssignment['id'] as String?;
            assignmentStatus = status;
            assignmentDriverId = rawAssignment['driver_id'] as String?;
            break;
          }
        }
      }
    }

    return OnlineOrder(
      id: map['id'] as String?,
      orderNumber: _orderNumberFromTicket(_requiredString(map, 'ticket_code')),
      customerName: _requiredString(map, 'customer_name'),
      whatsappNumber: map['customer_whatsapp'] as String? ?? '',
      type: _parseOrderType(_requiredString(map, 'order_type')),
      address: map['delivery_address'] as String?,
      items: rawItems
          .map((item) {
            if (item is! Map) {
              throw const FormatException(
                'order_items harus berisi objek pesanan.',
              );
            }
            return OnlineOrderItem.fromMap(Map<String, dynamic>.from(item));
          })
          .toList(growable: false),
      subtotalMenu: _requiredInt(map, 'subtotal_amount'),
      deliveryFee: _requiredInt(map, 'shipping_fee'),
      pb1Amount: _requiredInt(map, 'pb1_amount'),
      totalAmount: _requiredInt(map, 'total_amount'),
      assignedDriverId: map['ojek_id'] as String? ?? assignmentDriverId,
      assignedAssignmentId: assignmentId,
      assignedAssignmentStatus: assignmentStatus,
      deliveryLatitude: _optionalDouble(map, 'delivery_lat'),
      deliveryLongitude: _optionalDouble(map, 'delivery_lng'),
      paymentMethod: _parsePaymentMethod(
        _requiredString(map, 'payment_method'),
      ),
      paymentStatus: _parsePaymentStatus(
        _requiredString(map, 'payment_status'),
      ),
      status: _parseOrderStatus(_requiredString(map, 'order_status')),
      timestamps: StatusTimestamp(
        createdAt: _requiredDateTime(map, 'created_at'),
        confirmedAt: _optionalDateTime(map, 'confirmed_at'),
        processedAt: _optionalDateTime(map, 'processed_at'),
        deliveredAt: _optionalDateTime(map, 'delivered_at'),
        completedAt: _optionalDateTime(map, 'completed_at'),
        rejectedAt: _optionalDateTime(map, 'rejected_at'),
      ),
      rejectionReason: map['rejection_reason'] as String?,
    );
  }
}

String _requiredString(Map<String, dynamic> map, String field) {
  final value = map[field];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('$field harus berupa teks.');
  }
  return value;
}

int _requiredInt(Map<String, dynamic> map, String field) {
  final value = map[field];
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) {
    final parsed = int.tryParse(value);
    if (parsed != null) return parsed;
    final decimal = double.tryParse(value);
    if (decimal != null) return decimal.round();
  }
  throw FormatException('$field harus berupa angka.');
}

DateTime _requiredDateTime(Map<String, dynamic> map, String field) {
  final value = _requiredString(map, field);
  final parsed = DateTime.tryParse(value);
  if (parsed == null) {
    throw FormatException('$field harus berupa tanggal ISO 8601.');
  }
  return parsed;
}

DateTime? _optionalDateTime(Map<String, dynamic> map, String field) {
  final value = map[field];
  if (value == null) return null;
  if (value is! String) {
    throw FormatException('$field harus berupa tanggal ISO 8601.');
  }
  final parsed = DateTime.tryParse(value);
  if (parsed == null) {
    throw FormatException('$field harus berupa tanggal ISO 8601.');
  }
  return parsed;
}

double? _optionalDouble(Map<String, dynamic> map, String field) {
  final value = map[field];
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) {
    final parsed = double.tryParse(value);
    if (parsed != null) return parsed;
  }
  throw FormatException('$field harus berupa koordinat numerik.');
}

String _orderNumberFromTicket(String ticketCode) =>
    ticketCode.startsWith('#') ? ticketCode : '#$ticketCode';

OnlineOrderType _parseOrderType(String value) => switch (value) {
  'DELIVERY' => OnlineOrderType.delivery,
  'PICKUP' => OnlineOrderType.pickup,
  _ => throw FormatException('order_type tidak didukung: $value'),
};

OnlinePaymentMethod _parsePaymentMethod(String value) => switch (value) {
  'QRIS' => OnlinePaymentMethod.qris,
  'CASH' => OnlinePaymentMethod.cash,
  _ => throw FormatException('payment_method tidak didukung: $value'),
};

OnlinePaymentStatus _parsePaymentStatus(String value) => switch (value) {
  'PAID' => OnlinePaymentStatus.lunas,
  'PENDING' => OnlinePaymentStatus.kasir,
  _ => throw FormatException('payment_status tidak didukung: $value'),
};

OnlineOrderStatus _parseOrderStatus(String value) => switch (value) {
  'MENUNGGU_KONFIRMASI' => OnlineOrderStatus.menungguKonfirmasi,
  'DIPROSES' => OnlineOrderStatus.diproses,
  'DIANTAR' => OnlineOrderStatus.diantar,
  'SELESAI' => OnlineOrderStatus.selesai,
  'DITOLAK' => OnlineOrderStatus.ditolak,
  _ => throw FormatException('order_status tidak didukung: $value'),
};

String formatWibTime(DateTime dateTime) {
  final wibTime = dateTime.toUtc().add(const Duration(hours: 7));
  final hour = wibTime.hour.toString().padLeft(2, '0');
  final minute = wibTime.minute.toString().padLeft(2, '0');
  return '$hour:$minute WIB';
}

String formatRelativeDuration(DateTime dateTime, {DateTime? now}) {
  final difference = (now ?? DateTime.now()).difference(dateTime);
  if (difference.isNegative || difference.inSeconds < 60) {
    return 'baru saja';
  }
  if (difference.inMinutes < 60) {
    return '${difference.inMinutes} mnt lalu';
  }
  if (difference.inHours < 24) {
    return '${difference.inHours} jam lalu';
  }
  return '${difference.inDays} hari lalu';
}

List<OnlineOrder> createDemoOnlineOrders({DateTime? now}) {
  final referenceTime = now ?? DateTime.now();
  return [
    _demoOrder(
      referenceTime: referenceTime,
      orderNumber: '#KD-5091',
      customerName: 'Nadia Paramita',
      whatsappNumber: '0812-3456-7810',
      type: OnlineOrderType.delivery,
      address: 'Jl. Tebet Barat Dalam VIII No. 12, Jakarta Selatan',
      driverNote: 'Rumah pagar hitam, hubungi saat tiba.',
      distanceKm: 2.4,
      estimatedDeliveryMinutes: 18,
      items: const [
        OnlineOrderItem(
          name: 'Pentol Kuah Pedas',
          quantity: 2,
          unitPrice: 20000,
          variations: ['Level pedas 2'],
          toppings: ['Extra pentol'],
          kitchenNote: 'Sambal dipisah.',
        ),
        OnlineOrderItem(
          name: 'Es Teh Manis',
          quantity: 1,
          unitPrice: 7000,
          variations: ['Less sugar'],
        ),
      ],
      subtotalMenu: 47000,
      deliveryFee: 10000,
      paymentMethod: OnlinePaymentMethod.qris,
      paymentStatus: OnlinePaymentStatus.lunas,
      status: OnlineOrderStatus.menungguKonfirmasi,
      ageMinutes: 4,
    ),
    _demoOrder(
      referenceTime: referenceTime,
      orderNumber: '#KD-5090',
      customerName: 'Rafi Pratama',
      whatsappNumber: '0813-8211-4502',
      type: OnlineOrderType.pickup,
      items: const [
        OnlineOrderItem(
          name: 'Mie Ayam Bakso',
          quantity: 2,
          unitPrice: 18000,
          variations: ['Ukuran large'],
          toppings: ['Extra bakso'],
          kitchenNote: 'Satu porsi tanpa daun bawang.',
        ),
      ],
      subtotalMenu: 36000,
      deliveryFee: 0,
      paymentMethod: OnlinePaymentMethod.cash,
      paymentStatus: OnlinePaymentStatus.kasir,
      status: OnlineOrderStatus.menungguKonfirmasi,
      ageMinutes: 2,
    ),
    _demoOrder(
      referenceTime: referenceTime,
      orderNumber: '#KD-5089',
      customerName: 'Siti Rahmawati',
      whatsappNumber: '0857-1200-6789',
      type: OnlineOrderType.delivery,
      address: 'Apartemen Kalibata City Tower Flamboyan, unit 12-08',
      driverNote: 'Titip di lobi jika tidak ada jawaban.',
      distanceKm: 4.1,
      estimatedDeliveryMinutes: 28,
      items: const [
        OnlineOrderItem(
          name: 'Dimsum Mentai Bakar (4 Pcs)',
          quantity: 2,
          unitPrice: 24000,
          toppings: ['Keju mozzarella'],
        ),
        OnlineOrderItem(
          name: 'Es Kopi Susu Aren',
          quantity: 1,
          unitPrice: 18000,
          variations: ['Less sugar', 'Normal ice'],
        ),
      ],
      subtotalMenu: 66000,
      deliveryFee: 14000,
      paymentMethod: OnlinePaymentMethod.qris,
      paymentStatus: OnlinePaymentStatus.lunas,
      status: OnlineOrderStatus.diproses,
      ageMinutes: 14,
    ),
    _demoOrder(
      referenceTime: referenceTime,
      orderNumber: '#KD-5088',
      customerName: 'Hendra Gunawan',
      whatsappNumber: '0819-4400-2201',
      type: OnlineOrderType.pickup,
      items: const [
        OnlineOrderItem(
          name: 'Keripik Pisang',
          quantity: 3,
          unitPrice: 12000,
          variations: ['Rasa cokelat'],
        ),
      ],
      subtotalMenu: 36000,
      deliveryFee: 0,
      paymentMethod: OnlinePaymentMethod.cash,
      paymentStatus: OnlinePaymentStatus.kasir,
      status: OnlineOrderStatus.diproses,
      ageMinutes: 11,
    ),
    _demoOrder(
      referenceTime: referenceTime,
      orderNumber: '#KD-5087',
      customerName: 'Dian Puspita',
      whatsappNumber: '0812-9090-1010',
      type: OnlineOrderType.delivery,
      address: 'Jl. Cikoko Barat III No. 4, Pancoran',
      driverNote: 'Masuk gang di samping minimarket.',
      distanceKm: 3.2,
      estimatedDeliveryMinutes: 22,
      items: const [
        OnlineOrderItem(
          name: 'Mie Ayam Bakso',
          quantity: 1,
          unitPrice: 18000,
          variations: ['Level pedas 1'],
        ),
        OnlineOrderItem(
          name: 'Dimsum Mentai Bakar (4 Pcs)',
          quantity: 1,
          unitPrice: 24000,
          kitchenNote: 'Saus mentai sedikit.',
        ),
      ],
      subtotalMenu: 42000,
      deliveryFee: 12000,
      paymentMethod: OnlinePaymentMethod.qris,
      paymentStatus: OnlinePaymentStatus.lunas,
      status: OnlineOrderStatus.diantar,
      ageMinutes: 42,
    ),
    _demoOrder(
      referenceTime: referenceTime,
      orderNumber: '#KD-5086',
      customerName: 'Fajar Maulana',
      whatsappNumber: '0856-7001-2299',
      type: OnlineOrderType.pickup,
      items: const [
        OnlineOrderItem(
          name: 'Telur Gulung Mozzarella',
          quantity: 2,
          unitPrice: 15000,
          toppings: ['Saus sambal'],
          kitchenNote: 'Saus dipisah.',
        ),
      ],
      subtotalMenu: 30000,
      deliveryFee: 0,
      paymentMethod: OnlinePaymentMethod.cash,
      paymentStatus: OnlinePaymentStatus.kasir,
      status: OnlineOrderStatus.diantar,
      ageMinutes: 35,
    ),
    _demoOrder(
      referenceTime: referenceTime,
      orderNumber: '#KD-5085',
      customerName: 'Rizky Ramadhan',
      whatsappNumber: '0812-7733-8456',
      type: OnlineOrderType.delivery,
      address: 'Jl. Prof. Dr. Soepomo No. 28, Tebet',
      driverNote: 'Kirim ke resepsionis kantor.',
      distanceKm: 1.8,
      estimatedDeliveryMinutes: 14,
      items: const [
        OnlineOrderItem(
          name: 'Bakmie Spesial Komplit',
          quantity: 2,
          unitPrice: 28000,
          variations: ['Mie karet', 'Level pedas 1'],
          toppings: ['Ekstra saus mentai'],
        ),
      ],
      subtotalMenu: 56000,
      deliveryFee: 8000,
      paymentMethod: OnlinePaymentMethod.qris,
      paymentStatus: OnlinePaymentStatus.lunas,
      status: OnlineOrderStatus.selesai,
      ageMinutes: 95,
    ),
    _demoOrder(
      referenceTime: referenceTime,
      orderNumber: '#KD-5084',
      customerName: 'Maya Anindita',
      whatsappNumber: '0813-9922-1840',
      type: OnlineOrderType.pickup,
      items: const [
        OnlineOrderItem(
          name: 'Es Kopi Susu Aren',
          quantity: 2,
          unitPrice: 18000,
          variations: ['Less sugar', 'Normal ice'],
        ),
      ],
      subtotalMenu: 36000,
      deliveryFee: 0,
      paymentMethod: OnlinePaymentMethod.cash,
      paymentStatus: OnlinePaymentStatus.kasir,
      status: OnlineOrderStatus.selesai,
      ageMinutes: 72,
    ),
    _demoOrder(
      referenceTime: referenceTime,
      orderNumber: '#KD-5083',
      customerName: 'Bima Saputra',
      whatsappNumber: '0878-4550-9011',
      type: OnlineOrderType.delivery,
      address: 'Jl. Pengadegan Timur I No. 19, Pancoran',
      driverNote: 'Alamat tidak ditemukan, pelanggan membatalkan.',
      rejectionReason: 'Pelanggan meminta pembatalan sebelum pesanan diproses.',
      distanceKm: 5.6,
      estimatedDeliveryMinutes: 35,
      items: const [
        OnlineOrderItem(
          name: 'Pentol Kuah Pedas',
          quantity: 1,
          unitPrice: 15000,
          variations: ['Level pedas 3'],
        ),
      ],
      subtotalMenu: 15000,
      deliveryFee: 16000,
      paymentMethod: OnlinePaymentMethod.cash,
      paymentStatus: OnlinePaymentStatus.kasir,
      status: OnlineOrderStatus.ditolak,
      ageMinutes: 28,
    ),
    _demoOrder(
      referenceTime: referenceTime,
      orderNumber: '#KD-5082',
      customerName: 'Dian Sastrowidjoyo',
      whatsappNumber: '0811-2200-8940',
      type: OnlineOrderType.delivery,
      address: 'Jl. Tebet Raya No. 45, Jakarta Selatan',
      driverNote: 'Pelanggan meminta pembatalan sebelum dapur memproses.',
      rejectionReason: 'Pelanggan membatalkan pesanan melalui WhatsApp.',
      distanceKm: 2.7,
      estimatedDeliveryMinutes: 20,
      items: const [
        OnlineOrderItem(
          name: 'Dimsum Mentai Bakar (4 Pcs)',
          quantity: 1,
          unitPrice: 24000,
          toppings: ['Saus mentai pedas sedang'],
          kitchenNote: 'Sendok plastik dan tisu.',
        ),
      ],
      subtotalMenu: 24000,
      deliveryFee: 10000,
      paymentMethod: OnlinePaymentMethod.qris,
      paymentStatus: OnlinePaymentStatus.lunas,
      status: OnlineOrderStatus.ditolak,
      ageMinutes: 19,
    ),
  ];
}

OnlineOrder _demoOrder({
  required DateTime referenceTime,
  required String orderNumber,
  required String customerName,
  required String whatsappNumber,
  required OnlineOrderType type,
  required List<OnlineOrderItem> items,
  required int subtotalMenu,
  required int deliveryFee,
  required OnlinePaymentMethod paymentMethod,
  required OnlinePaymentStatus paymentStatus,
  required OnlineOrderStatus status,
  required int ageMinutes,
  String? address,
  String? driverNote,
  double? distanceKm,
  int? estimatedDeliveryMinutes,
  String? rejectionReason,
}) {
  final createdAt = referenceTime.subtract(Duration(minutes: ageMinutes));
  final confirmedAt =
      status == OnlineOrderStatus.menungguKonfirmasi ||
          status == OnlineOrderStatus.ditolak
      ? null
      : createdAt.add(const Duration(minutes: 3));
  final processedAt = switch (status) {
    OnlineOrderStatus.diproses ||
    OnlineOrderStatus.diantar ||
    OnlineOrderStatus.selesai => createdAt.add(const Duration(minutes: 8)),
    _ => null,
  };
  final deliveredAt = switch (status) {
    OnlineOrderStatus.diantar ||
    OnlineOrderStatus.selesai => createdAt.add(const Duration(minutes: 30)),
    _ => null,
  };

  return OnlineOrder(
    orderNumber: orderNumber,
    customerName: customerName,
    whatsappNumber: whatsappNumber,
    type: type,
    address: address,
    driverNote: driverNote,
    distanceKm: distanceKm,
    estimatedDeliveryMinutes: estimatedDeliveryMinutes,
    rejectionReason: rejectionReason,
    items: items,
    subtotalMenu: subtotalMenu,
    deliveryFee: deliveryFee,
    paymentMethod: paymentMethod,
    paymentStatus: paymentStatus,
    status: status,
    timestamps: StatusTimestamp(
      createdAt: createdAt,
      confirmedAt: confirmedAt,
      processedAt: processedAt,
      deliveredAt: deliveredAt,
      completedAt: status == OnlineOrderStatus.selesai
          ? createdAt.add(const Duration(minutes: 38))
          : null,
      rejectedAt: status == OnlineOrderStatus.ditolak
          ? createdAt.add(const Duration(minutes: 5))
          : null,
    ),
  );
}
