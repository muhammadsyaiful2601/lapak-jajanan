import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/data/models/models.dart';
import 'package:lapak_jajanan/features/owner/owner_analytics.dart';
import 'package:lapak_jajanan/features/owner/owner_analytics_page.dart';
import 'package:lapak_jajanan/features/owner/owner_analytics_service.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('OwnerAnalytics.fromOrders', () {
    test('hanya merangkum pesanan selesai dan lunas', () {
      final analytics = OwnerAnalytics.fromOrders([
        _order(
          paymentMethod: 'CASH',
          orderType: 'DELIVERY',
          subtotal: 25000,
          items: const [
            {'menu_name': 'Pentol', 'quantity': 2, 'subtotal': 20000},
            {'menu_name': 'Es Teh', 'quantity': 1, 'subtotal': 5000},
          ],
        ),
        _order(
          paymentMethod: 'QRIS',
          orderType: 'PICKUP',
          subtotal: 18000,
          items: const [
            {'menu_name': 'Pentol', 'quantity': 1, 'subtotal': 18000},
          ],
        ),
        _order(
          paymentMethod: 'CASH',
          orderType: 'PICKUP',
          subtotal: 10000,
          orderStatus: 'DIPROSES',
          items: const [
            {'menu_name': 'Pentol', 'quantity': 1, 'subtotal': 10000},
          ],
        ),
        _order(
          paymentMethod: 'QRIS',
          orderType: 'DELIVERY',
          subtotal: 7000,
          paymentStatus: 'PENDING',
          items: const [
            {'menu_name': 'Es Teh', 'quantity': 1, 'subtotal': 7000},
          ],
        ),
      ]);

      expect(analytics.completedOrderCount, 2);
      expect(analytics.productRevenue, 43000);
      expect(analytics.paymentMethods[OwnerPaymentMethod.cash]!.revenue, 25000);
      expect(analytics.paymentMethods[OwnerPaymentMethod.qris]!.revenue, 18000);
      expect(analytics.orderTypes[OwnerOrderType.delivery]!.orderCount, 1);
      expect(analytics.orderTypes[OwnerOrderType.pickup]!.orderCount, 1);
      expect(analytics.bestSellingMenus.first.name, 'Pentol');
      expect(analytics.bestSellingMenus.first.quantitySold, 3);
    });

    test('mengurutkan menu berdasar kuantitas lalu pendapatan', () {
      final analytics = OwnerAnalytics.fromOrders([
        _order(
          paymentMethod: 'CASH',
          orderType: 'PICKUP',
          subtotal: 15000,
          items: const [
            {'menu_name': 'Menu B', 'quantity': 1, 'subtotal': 10000},
            {'menu_name': 'Menu A', 'quantity': 1, 'subtotal': 5000},
          ],
        ),
      ]);

      expect(analytics.bestSellingMenus.map((menu) => menu.name), [
        'Menu B',
        'Menu A',
      ]);
    });

    test('mengembalikan laporan kosong bila belum ada transaksi valid', () {
      final analytics = OwnerAnalytics.fromOrders(const []);

      expect(analytics.completedOrderCount, 0);
      expect(analytics.productRevenue, 0);
      expect(analytics.bestSellingMenus, isEmpty);
      expect(analytics.paymentMethods[OwnerPaymentMethod.cash]!.orderCount, 0);
      expect(analytics.orderTypes[OwnerOrderType.delivery]!.orderCount, 0);
    });
  });

  testWidgets('dashboard owner menampilkan tiga laporan dalam mode pratinjau', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: Scaffold(body: OwnerAnalyticsPage())),
      ),
    );

    expect(find.text('Analitik Owner'), findsOneWidget);
    expect(find.text('Data pratinjau'), findsOneWidget);
    expect(find.text('Metode Pembayaran'), findsOneWidget);
    expect(find.text('Jenis Pesanan'), findsOneWidget);
    expect(find.text('Menu Terlaris'), findsOneWidget);
    expect(find.text('Pentol Kuah Pedas'), findsOneWidget);
    expect(find.text('Pesanan selesai & lunas'), findsOneWidget);
  });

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

Map<String, dynamic> _order({
  required String paymentMethod,
  required String orderType,
  required num subtotal,
  required List<Map<String, Object>> items,
  String orderStatus = 'SELESAI',
  String paymentStatus = 'PAID',
}) {
  return {
    'order_status': orderStatus,
    'payment_status': paymentStatus,
    'payment_method': paymentMethod,
    'order_type': orderType,
    'subtotal_amount': subtotal,
    'order_items': items,
  };
}
