import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/features/admin/models/online_order_model.dart';

void main() {
  test('online order transitions record the corresponding timestamps', () {
    final createdAt = DateTime.utc(2026, 12, 8, 10);
    final confirmedAt = createdAt.add(const Duration(minutes: 2));
    final order = OnlineOrder(
      orderNumber: '#KD-5092',
      customerName: 'Nadia Paramita',
      whatsappNumber: '0812-3456-7810',
      type: OnlineOrderType.delivery,
      items: const [],
      subtotalMenu: 50000,
      deliveryFee: 10000,
      paymentMethod: OnlinePaymentMethod.qris,
      paymentStatus: OnlinePaymentStatus.lunas,
      status: OnlineOrderStatus.menungguKonfirmasi,
      timestamps: StatusTimestamp(createdAt: createdAt),
    );

    final processingOrder = order.transitionTo(
      OnlineOrderStatus.diproses,
      at: confirmedAt,
    );
    final deliveryOrder = processingOrder.transitionTo(
      OnlineOrderStatus.diantar,
      at: confirmedAt.add(const Duration(minutes: 10)),
    );
    final completedAt = confirmedAt.add(const Duration(minutes: 20));
    final completedOrder = deliveryOrder.transitionTo(
      OnlineOrderStatus.selesai,
      at: completedAt,
    );

    expect(order.status, OnlineOrderStatus.menungguKonfirmasi);
    expect(order.timestamps.confirmedAt, isNull);
    expect(processingOrder.timestamps.confirmedAt, confirmedAt);
    expect(processingOrder.timestamps.processedAt, confirmedAt);
    expect(
      deliveryOrder.timestamps.deliveredAt,
      confirmedAt.add(const Duration(minutes: 10)),
    );
    expect(completedOrder.status, OnlineOrderStatus.selesai);
    expect(completedOrder.timestamps.confirmedAt, confirmedAt);
    expect(completedOrder.timestamps.processedAt, confirmedAt);
    expect(
      completedOrder.timestamps.deliveredAt,
      confirmedAt.add(const Duration(minutes: 10)),
    );
    expect(completedOrder.timestamps.completedAt, completedAt);
    expect(deliveryOrder.totalPayment, 65000);
    expect(deliveryOrder.pb1, 5000);
  });

  test('rejects invalid transitions and transitions before order creation', () {
    final createdAt = DateTime.utc(2026, 12, 8, 10);
    final order = OnlineOrder(
      orderNumber: '#KD-5093',
      customerName: 'Rafi Pratama',
      whatsappNumber: '0813-8211-4502',
      type: OnlineOrderType.pickup,
      items: const [],
      subtotalMenu: 18000,
      deliveryFee: 0,
      paymentMethod: OnlinePaymentMethod.cash,
      paymentStatus: OnlinePaymentStatus.kasir,
      status: OnlineOrderStatus.menungguKonfirmasi,
      timestamps: StatusTimestamp(createdAt: createdAt),
    );

    expect(
      () => order.transitionTo(OnlineOrderStatus.selesai),
      throwsStateError,
    );
    expect(
      () => order.transitionTo(
        OnlineOrderStatus.diproses,
        at: createdAt.subtract(const Duration(seconds: 1)),
      ),
      throwsArgumentError,
    );
    expect(
      () => order.transitionTo(OnlineOrderStatus.ditolak),
      throwsArgumentError,
    );
    final rejectedOrder = order.transitionTo(
      OnlineOrderStatus.ditolak,
      at: createdAt.add(const Duration(minutes: 1)),
      rejectionReason: 'Stok menu habis',
    );
    expect(rejectedOrder.rejectionReason, 'Stok menu habis');
    expect(
      rejectedOrder.timestamps.rejectedAt,
      createdAt.add(const Duration(minutes: 1)),
    );
  });

  test('demo orders cover each status and pickup status has a clear label', () {
    final orders = createDemoOnlineOrders(now: DateTime.utc(2026, 12, 8, 10));

    expect(orders, hasLength(10));
    expect(
      orders.map((order) => order.status).toSet(),
      OnlineOrderStatus.values.toSet(),
    );
    expect(orders.first.paymentLabel, 'QRIS • Lunas');
    expect(orders[5].currentStatusLabel, 'Siap Diambil');
  });

  test('Supabase order map includes item, payment, and status data', () {
    final order = OnlineOrder.fromMap({
      'ticket_code': 'TKT-101',
      'customer_name': 'Pelanggan Supabase',
      'customer_whatsapp': '6281234567890',
      'order_type': 'DELIVERY',
      'ojek_id': 'ojek-1',
      'delivery_address': 'Jl. Contoh No. 12',
      'delivery_lat': -6.2241,
      'delivery_lng': 106.8095,
      'subtotal_amount': '47000.00',
      'shipping_fee': '10000.00',
      'pb1_amount': '4700.00',
      'total_amount': '61700.00',
      'payment_method': 'QRIS',
      'payment_status': 'PAID',
      'order_status': 'DIPROSES',
      'created_at': '2026-12-17T10:00:00Z',
      'confirmed_at': '2026-12-17T10:02:00Z',
      'processed_at': '2026-12-17T10:03:00Z',
      'delivered_at': null,
      'completed_at': null,
      'order_items': [
        {
          'menu_name': 'Pentol Kuah',
          'selected_toppings': ['Extra pentol'],
          'quantity': 2,
          'unit_price': '20000.00',
          'item_note': 'Sambal dipisah',
        },
      ],
    });

    expect(order.orderNumber, '#TKT-101');
    expect(order.customerName, 'Pelanggan Supabase');
    expect(order.type, OnlineOrderType.delivery);
    expect(order.assignedDriverId, 'ojek-1');
    expect(order.deliveryLatitude, -6.2241);
    expect(order.deliveryLongitude, 106.8095);
    expect(order.paymentLabel, 'QRIS • Lunas');
    expect(order.status, OnlineOrderStatus.diproses);
    expect(order.subtotalMenu, 47000);
    expect(order.deliveryFee, 10000);
    expect(order.pb1, 4700);
    expect(order.totalPayment, 61700);
    expect(order.items.single.name, 'Pentol Kuah');
    expect(order.items.single.toppings, ['Extra pentol']);
    expect(order.items.single.kitchenNote, 'Sambal dipisah');
    expect(order.timestamps.confirmedAt?.toUtc().hour, 10);
  });

  test('pending driver assignment restores its driver on reload', () {
    final order = OnlineOrder.fromMap({
      'id': '10000000-0000-4000-8000-000000000001',
      'ticket_code': 'TKT-102',
      'customer_name': 'Pelanggan Supabase',
      'order_type': 'DELIVERY',
      'delivery_address': 'Jl. Contoh No. 12',
      'subtotal_amount': 47000,
      'shipping_fee': 10000,
      'pb1_amount': 4700,
      'total_amount': 61700,
      'payment_method': 'QRIS',
      'payment_status': 'PAID',
      'order_status': 'DIPROSES',
      'created_at': '2026-12-17T10:00:00Z',
      'order_items': const [],
      'driver_assignments': [
        {
          'id': '30000000-0000-4000-8000-000000000001',
          'driver_id': '20000000-0000-4000-8000-000000000001',
          'status': 'PENDING',
        },
      ],
    });

    expect(order.assignedAssignmentId, '30000000-0000-4000-8000-000000000001');
    expect(order.assignedDriverId, '20000000-0000-4000-8000-000000000001');
    expect(order.assignedAssignmentStatus, 'PENDING');
  });

  test('time helpers format WIB and relative durations', () {
    final now = DateTime.utc(2026, 12, 8, 10);

    expect(formatWibTime(DateTime.utc(2026, 12, 8, 17, 5)), '00:05 WIB');
    expect(
      formatRelativeDuration(
        now.subtract(const Duration(minutes: 4)),
        now: now,
      ),
      '4 mnt lalu',
    );
  });
}
