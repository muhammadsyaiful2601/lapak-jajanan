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
    expect(deliveryOrder.totalPayment, 60000);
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
      paymentStatus: OnlinePaymentStatus.pending,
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

  test('cashier payment confirmation preserves fulfillment status', () {
    final createdAt = DateTime.utc(2026, 12, 8, 10);
    final paidAt = createdAt.add(const Duration(minutes: 5));
    final order = OnlineOrder(
      orderNumber: '#TKT-5094',
      customerName: 'Nadia Paramita',
      whatsappNumber: '0812-3456-7810',
      type: OnlineOrderType.pickup,
      items: const [],
      subtotalMenu: 18000,
      deliveryFee: 0,
      paymentMethod: OnlinePaymentMethod.cash,
      paymentStatus: OnlinePaymentStatus.pending,
      status: OnlineOrderStatus.diproses,
      timestamps: StatusTimestamp(createdAt: createdAt),
    );

    final paidOrder = order.confirmCashPayment(at: paidAt);

    expect(order.paymentStatus, OnlinePaymentStatus.pending);
    expect(order.status, OnlineOrderStatus.diproses);
    expect(paidOrder.paymentStatus, OnlinePaymentStatus.lunas);
    expect(paidOrder.paidAt, paidAt);
    expect(paidOrder.status, OnlineOrderStatus.diproses);
    expect(paidOrder.paymentLabel, 'Tunai • Lunas');
    expect(paidOrder.canConfirmCashPayment, isFalse);
  });

  test(
    'completing an unpaid cash order confirms payment at completion time',
    () {
      final createdAt = DateTime.utc(2026, 12, 8, 10);
      final completedAt = createdAt.add(const Duration(minutes: 20));
      final order = OnlineOrder(
        orderNumber: '#TKT-5095',
        customerName: 'Rafi Pratama',
        whatsappNumber: '0813-8211-4502',
        type: OnlineOrderType.pickup,
        items: const [],
        subtotalMenu: 18000,
        deliveryFee: 0,
        paymentMethod: OnlinePaymentMethod.cash,
        paymentStatus: OnlinePaymentStatus.pending,
        status: OnlineOrderStatus.diantar,
        timestamps: StatusTimestamp(createdAt: createdAt),
      );

      final completedOrder = order.transitionTo(
        OnlineOrderStatus.selesai,
        at: completedAt,
      );

      expect(completedOrder.status, OnlineOrderStatus.selesai);
      expect(completedOrder.paymentStatus, OnlinePaymentStatus.lunas);
      expect(completedOrder.paidAt, completedAt);
      expect(completedOrder.paymentLabel, 'Tunai • Lunas');
    },
  );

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
