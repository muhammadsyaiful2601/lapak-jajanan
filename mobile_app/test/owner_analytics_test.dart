import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/data/models/models.dart';
import 'package:lapak_jajanan/features/owner/owner_analytics_service.dart';

void main() {
  test('owner summary separates product revenue from shipping', () {
    final service = OwnerAnalyticsService(client: null);
    final orders = [
      OrderModel(
        id: '1',
        ticketCode: 'TKT-1',
        orderSource: OrderSource.webQr,
        orderType: OrderType.delivery,
        customerName: 'Pelanggan A',
        paymentMethod: PaymentMethod.cash,
        paymentStatus: PaymentStatus.paid,
        orderStatus: OrderStatus.selesai,
        subtotalAmount: 50_000,
        totalAmount: 57_000,
        shippingFee: 7_000,
        createdAt: DateTime.utc(2026, 1, 1, 10),
        confirmedAt: DateTime.utc(2026, 1, 1, 10, 5),
        completedAt: DateTime.utc(2026, 1, 1, 10, 20),
      ),
      OrderModel(
        id: '2',
        ticketCode: 'TKT-2',
        orderSource: OrderSource.posWalkin,
        orderType: OrderType.pickup,
        customerName: 'Pelanggan B',
        paymentMethod: PaymentMethod.qris,
        paymentStatus: PaymentStatus.paid,
        orderStatus: OrderStatus.diproses,
        subtotalAmount: 30_000,
        totalAmount: 30_000,
        shippingFee: 0,
        createdAt: DateTime.utc(2026, 1, 1, 11),
      ),
    ];

    final summary = service.summarize(orders);

    expect(summary.productRevenue, 80_000);
    expect(summary.shippingRevenue, 7_000);
    expect(summary.totalSales, 87_000);
    expect(summary.transactionCount, 2);
    expect(summary.completedCount, 1);
    expect(summary.completionRate, 50);
    expect(summary.averageProcessingMinutes, 15);
  });
}
