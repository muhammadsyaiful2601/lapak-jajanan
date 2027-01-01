import 'dart:math';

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
    OnlineOrderStatus.diproses => 'Diproses di Dapur',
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

enum OnlinePaymentStatus { pending, lunas, expired, failed, refunded }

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
}

class OnlineOrder {
  const OnlineOrder({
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
    this.address,
    this.driverNote,
    this.distanceKm,
    this.estimatedDeliveryMinutes,
    this.rejectionReason,
    this.id,
    this.ticketCode,
    this.paidAt,
    this.driverName,
    this.driverPlate,
    this.driverWhatsApp,
    this.deliveryLat,
    this.deliveryLng,
    this.ojekId,
    this.paymentProofUrl,
    this.isPreorder = false,
  }) : assert(subtotalMenu >= 0),
       assert(deliveryFee >= 0);

  /// ID baris `public.orders` (null untuk data pratinjau lokal).
  final String? id;

  /// `orders.ojek_id`: ojek yang ditugaskan (null bila belum ada).
  final String? ojekId;
  final String? paymentProofUrl;
  final bool isPreorder;

  /// Nomor WhatsApp ojek (dari `ojek_drivers.whatsapp_number`).
  final String? driverWhatsApp;

  /// Koordinat titik antar pelanggan (`orders.delivery_lat`/`delivery_lng`).
  final double? deliveryLat;
  final double? deliveryLng;

  /// `orders.ticket_code` asli, mis. `TKT-101` (null untuk data pratinjau).
  final String? ticketCode;
  final DateTime? paidAt;

  /// Nama & pelat ojek yang ditugaskan, bila ada.
  final String? driverName;
  final String? driverPlate;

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
  final OnlinePaymentMethod paymentMethod;
  final OnlinePaymentStatus paymentStatus;
  final OnlineOrderStatus status;
  final StatusTimestamp timestamps;

  int get totalPayment => subtotalMenu + deliveryFee;

  String get paymentLabel {
    final method = switch (paymentMethod) {
      OnlinePaymentMethod.qris => 'QRIS',
      OnlinePaymentMethod.cash => 'Tunai',
    };
    final payment = switch (paymentStatus) {
      OnlinePaymentStatus.lunas => 'Lunas',
      OnlinePaymentStatus.pending =>
        paymentMethod == OnlinePaymentMethod.cash
            ? 'Bayar di Kasir'
            : 'Belum Dibayar',
      OnlinePaymentStatus.expired => 'Kedaluwarsa',
      OnlinePaymentStatus.failed => 'Gagal',
      OnlinePaymentStatus.refunded => 'Direfund',
    };
    return '$method • $payment';
  }

  bool get canConfirmCashPayment =>
      paymentMethod == OnlinePaymentMethod.cash &&
      paymentStatus == OnlinePaymentStatus.pending &&
      status != OnlineOrderStatus.selesai &&
      status != OnlineOrderStatus.ditolak;

  bool get canConfirmQrisPayment =>
      paymentMethod == OnlinePaymentMethod.qris &&
      paymentStatus == OnlinePaymentStatus.pending &&
      paymentProofUrl != null &&
      paymentProofUrl!.isNotEmpty &&
      status != OnlineOrderStatus.selesai &&
      status != OnlineOrderStatus.ditolak;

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
      paymentMethod: paymentMethod,
      paymentStatus:
          nextStatus == OnlineOrderStatus.selesai &&
              paymentMethod == OnlinePaymentMethod.cash &&
              paymentStatus == OnlinePaymentStatus.pending
          ? OnlinePaymentStatus.lunas
          : paymentStatus,
      status: nextStatus,
      timestamps: timestamps.recordTransition(nextStatus, changedAt),
      id: id,
      ticketCode: ticketCode,
      paidAt:
          nextStatus == OnlineOrderStatus.selesai &&
              paymentMethod == OnlinePaymentMethod.cash &&
              paymentStatus == OnlinePaymentStatus.pending
          ? paidAt ?? changedAt
          : paidAt,
      driverName: driverName,
      driverPlate: driverPlate,
      driverWhatsApp: driverWhatsApp,
      deliveryLat: deliveryLat,
      deliveryLng: deliveryLng,
      ojekId: ojekId,
      paymentProofUrl: paymentProofUrl,
      isPreorder: isPreorder,
    );
  }

  OnlineOrder confirmCashPayment({DateTime? at}) {
    if (!canConfirmCashPayment) {
      throw StateError('Pesanan ini tidak menunggu pembayaran tunai.');
    }

    final paidTime = at ?? DateTime.now();
    if (paidTime.isBefore(timestamps.createdAt)) {
      throw ArgumentError.value(
        paidTime,
        'at',
        'Waktu pembayaran tidak boleh lebih awal dari waktu pesanan masuk.',
      );
    }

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
      paymentStatus: OnlinePaymentStatus.lunas,
      status: status,
      timestamps: timestamps,
      id: id,
      ticketCode: ticketCode,
      paidAt: paidTime,
      driverName: driverName,
      driverPlate: driverPlate,
      driverWhatsApp: driverWhatsApp,
      deliveryLat: deliveryLat,
      deliveryLng: deliveryLng,
      ojekId: ojekId,
      paymentProofUrl: paymentProofUrl,
      isPreorder: isPreorder,
    );
  }

  OnlineOrder confirmQrisPayment({DateTime? at}) {
    if (!canConfirmQrisPayment) {
      throw StateError('Pesanan ini tidak menunggu verifikasi bukti pembayaran QRIS.');
    }

    final paidTime = at ?? DateTime.now();
    if (paidTime.isBefore(timestamps.createdAt)) {
      throw ArgumentError.value(
        paidTime,
        'at',
        'Waktu pembayaran tidak boleh lebih awal dari waktu pesanan masuk.',
      );
    }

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
      paymentStatus: OnlinePaymentStatus.lunas,
      status: status,
      timestamps: timestamps,
      id: id,
      ticketCode: ticketCode,
      paidAt: paidTime,
      driverName: driverName,
      driverPlate: driverPlate,
      driverWhatsApp: driverWhatsApp,
      deliveryLat: deliveryLat,
      deliveryLng: deliveryLng,
      ojekId: ojekId,
      paymentProofUrl: paymentProofUrl,
      isPreorder: isPreorder,
    );
  }

  /// Membangun [OnlineOrder] dari baris Supabase (`orders` + `order_items` +
  /// `ojek_drivers` + `lokasi`). Dipakai halaman kasir agar data yang diproses
  /// adalah pesanan sungguhan, bukan data pratinjau.
  ///
  /// Jika [storeLat]/[storeLng] diberikan dan kolom `distance_km` masih `null`
  /// (pesanan lama sebelum kolom ditambahkan), jarak dihitung ulang secara
  /// lokal dengan rumus Haversine sebagai fallback.
  factory OnlineOrder.fromSupabase(
    Map<String, dynamic> row, {
    List<Map<String, dynamic>> items = const [],
    double? storeLat,
    double? storeLng,
  }) {
    final rawItems = row['order_items'];
    final itemRows = rawItems is List
        ? rawItems.whereType<Map>()
        : items.whereType<Map>();

    final ojek = row['ojek_drivers'];
    final ojekRow = ojek is Map
        ? ojek
        : (ojek is List && ojek.isNotEmpty ? ojek.first : null);

    final lokasi = row['locations'];
    final lokasiRow = lokasi is Map ? lokasi : null;

    final ticket = (row['ticket_code'] ?? '').toString();
    final status = _onlineStatusFromDb(row['order_status']);

    final deliveryLat = _asDouble(row['delivery_lat']);
    final deliveryLng = _asDouble(row['delivery_lng']);
    final distanceKmFromDb = _asDouble(row['distance_km']);
    final resolvedStoreLat = storeLat ??
        (lokasiRow == null ? null : _asDouble(lokasiRow['latitude']));
    final resolvedStoreLng = storeLng ??
        (lokasiRow == null ? null : _asDouble(lokasiRow['longitude']));

    double? computedDistanceKm;
    if (distanceKmFromDb == null &&
        deliveryLat != null &&
        deliveryLng != null &&
        resolvedStoreLat != null &&
        resolvedStoreLng != null) {
      computedDistanceKm = _haversineDistanceKm(
        resolvedStoreLat, resolvedStoreLng, deliveryLat, deliveryLng);
    }
    final distanceKm = distanceKmFromDb ?? computedDistanceKm;

    return OnlineOrder(
      id: row['id']?.toString(),
      ticketCode: ticket.isEmpty ? null : ticket,
      orderNumber: ticket.isEmpty ? '#-' : '#$ticket',
      customerName: (row['customer_name'] ?? 'Pelanggan').toString(),
      whatsappNumber: (row['customer_whatsapp'] ?? '-').toString(),
      type: (row['order_type'] ?? '').toString() == 'PICKUP'
          ? OnlineOrderType.pickup
          : OnlineOrderType.delivery,
      address: _optionalString(row['delivery_address']),
      driverNote: null,
      items: [
        for (final item in itemRows)
          OnlineOrderItem(
            name: (item['menu_name'] ?? 'Menu').toString(),
            quantity: _asInt(item['quantity'], fallback: 1),
            unitPrice: _asInt(item['unit_price']),
            toppings: _toppingNames(item['selected_toppings']),
            kitchenNote: _optionalString(item['item_note']),
          ),
      ],
      subtotalMenu: _asInt(row['subtotal_amount']),
      deliveryFee: _asInt(row['shipping_fee']),
      paymentMethod: (row['payment_method'] ?? '').toString() == 'QRIS'
          ? OnlinePaymentMethod.qris
          : OnlinePaymentMethod.cash,
      paymentStatus: _onlinePaymentStatusFromDb(row['payment_status']),
      status: status,
      timestamps: StatusTimestamp(
        createdAt: _asDate(row['created_at']) ?? DateTime.now(),
        confirmedAt: _asDate(row['confirmed_at']),
        processedAt: _asDate(row['processed_at']),
        deliveredAt: _asDate(row['delivered_at']),
        completedAt: _asDate(row['completed_at']),
        rejectedAt: _asDate(row['rejected_at']),
      ),
      rejectionReason: _optionalString(row['rejection_reason']),
      paidAt: _asDate(row['paid_at']),
      driverName: ojekRow == null ? null : _optionalString(ojekRow['name']),
      driverPlate: ojekRow == null
          ? null
          : _optionalString(ojekRow['vehicle_plate']),
      driverWhatsApp: ojekRow == null
          ? null
          : _optionalString(ojekRow['whatsapp_number']),
      deliveryLat: deliveryLat,
      deliveryLng: deliveryLng,
      distanceKm: distanceKm,
      estimatedDeliveryMinutes: _asInt(row['estimated_minutes']),
      ojekId: _optionalString(row['ojek_id']),
       paymentProofUrl: _optionalString(row['payment_proof_url']),
       isPreorder: row['is_preorder'] == true,
    );
  }
}

/// Rumus Haversine: jarak lintas besar antara dua titik koordinasi dalam km.
double _haversineDistanceKm(
  double lat1,
  double lng1,
  double lat2,
  double lng2,
) {
  const earthRadiusKm = 6371.0;
  double toRad(double deg) => deg * pi / 180;

  final dLat = toRad(lat2 - lat1);
  final dLng = toRad(lng2 - lng1);
  final aLat1 = toRad(lat1);
  final aLat2 = toRad(lat2);

  final a =
      sin(dLat / 2) * sin(dLat / 2) +
      cos(aLat1) * cos(aLat2) * sin(dLng / 2) * sin(dLng / 2);

  return 2 * earthRadiusKm * asin(sqrt(a));
}

OnlinePaymentStatus _onlinePaymentStatusFromDb(Object? value) {
  return switch (value?.toString()) {
    'PAID' => OnlinePaymentStatus.lunas,
    'EXPIRED' => OnlinePaymentStatus.expired,
    'FAILED' => OnlinePaymentStatus.failed,
    'REFUNDED' => OnlinePaymentStatus.refunded,
    _ => OnlinePaymentStatus.pending,
  };
}

OnlineOrderStatus _onlineStatusFromDb(Object? value) {
  return switch (value?.toString()) {
    'DIPROSES' => OnlineOrderStatus.diproses,
    'DIANTAR' => OnlineOrderStatus.diantar,
    'SELESAI' => OnlineOrderStatus.selesai,
    'DITOLAK' => OnlineOrderStatus.ditolak,
    _ => OnlineOrderStatus.menungguKonfirmasi,
  };
}

double? _asDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

int _asInt(Object? value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

DateTime? _asDate(Object? value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString())?.toLocal();
}

String? _optionalString(Object? value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

List<String> _toppingNames(Object? value) {
  if (value is! List) return const [];
  return [
    for (final entry in value)
      if (entry is Map)
        (entry['topping_name'] ?? entry['name'] ?? '').toString()
      else
        entry.toString(),
  ]..removeWhere((name) => name.trim().isEmpty);
}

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
