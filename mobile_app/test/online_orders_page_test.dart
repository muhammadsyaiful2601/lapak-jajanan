import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/features/admin/models/online_order_model.dart';
import 'package:lapak_jajanan/features/admin/orders_page.dart';
import 'package:material_ui/material_ui.dart';

OnlineOrder _scrollTestOrder() {
  return OnlineOrder(
    orderNumber: '#TKT-116',
    customerName: 'Udin Gaming',
    whatsappNumber: '08123456789',
    type: OnlineOrderType.pickup,
    items: const [],
    subtotalMenu: 22000,
    deliveryFee: 0,
    paymentMethod: OnlinePaymentMethod.cash,
    paymentStatus: OnlinePaymentStatus.pending,
    status: OnlineOrderStatus.menungguKonfirmasi,
    timestamps: StatusTimestamp(createdAt: DateTime.utc(2026, 12, 12, 4)),
  );
}

List<OnlineOrder> _testOrders() {
  final now = DateTime.now().toUtc();
  final createdAt = now.subtract(const Duration(hours: 1));

  OnlineOrder order(
    String number,
    OnlineOrderStatus status, {
    String? whatsapp,
    OnlineOrderType type = OnlineOrderType.pickup,
    bool completedToday = false,
  }) {
    final timestamps = StatusTimestamp(
      createdAt: createdAt,
      confirmedAt:
          status == OnlineOrderStatus.diproses ||
              status == OnlineOrderStatus.diantar ||
              status == OnlineOrderStatus.selesai
          ? createdAt.add(const Duration(minutes: 5))
          : null,
      processedAt:
          status == OnlineOrderStatus.diproses ||
              status == OnlineOrderStatus.diantar ||
              status == OnlineOrderStatus.selesai
          ? createdAt.add(const Duration(minutes: 10))
          : null,
      deliveredAt:
          status == OnlineOrderStatus.diantar ||
              status == OnlineOrderStatus.selesai
          ? createdAt.add(const Duration(minutes: 20))
          : null,
      completedAt: completedToday ? now : null,
      rejectedAt: status == OnlineOrderStatus.ditolak ? now : null,
    );
    return OnlineOrder(
      orderNumber: number,
      customerName: number == '#KD-5091' ? 'Udin Gaming' : 'Pelanggan $number',
      whatsappNumber: whatsapp ?? '081234567899',
      type: type,
      address: 'Jl. Merdeka No. 10',
      driverNote: 'Rumah pagar hijau dekat masjid',
      items: const [
        OnlineOrderItem(name: 'Bakso Urat', quantity: 1, unitPrice: 22000),
      ],
      subtotalMenu: 22000,
      deliveryFee: type == OnlineOrderType.delivery ? 5000 : 0,
      paymentMethod: OnlinePaymentMethod.cash,
      paymentStatus: OnlinePaymentStatus.pending,
      status: status,
      timestamps: timestamps,
    );
  }

  return [
    order(
      '#KD-5091',
      OnlineOrderStatus.menungguKonfirmasi,
      whatsapp: '081234567810',
      type: OnlineOrderType.delivery,
    ),
    order('#KD-5090', OnlineOrderStatus.menungguKonfirmasi),
    order('#KD-5089', OnlineOrderStatus.diproses),
    order('#KD-5088', OnlineOrderStatus.diproses),
    order('#KD-5087', OnlineOrderStatus.diantar),
    order('#KD-5086', OnlineOrderStatus.diantar),
    order('#KD-5085', OnlineOrderStatus.selesai, completedToday: true),
    order('#KD-5084', OnlineOrderStatus.selesai, completedToday: true),
    order('#KD-5083', OnlineOrderStatus.ditolak),
    order('#KD-5082', OnlineOrderStatus.ditolak),
  ];
}

void main() {
  testWidgets('online orders dashboard filters its live table by search', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(home: OrdersPage(initialOrders: _testOrders())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pesanan Pelanggan Online'), findsOneWidget);
    expect(
      find.text('Live Order Feed Aktif • Auto-Refresh 15s'),
      findsOneWidget,
    );
    expect(find.text('10 pesanan ditampilkan'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('online-order-search')),
      'KD-5091',
    );
    await tester.pumpAndSettle();

    expect(find.text('#KD-5091'), findsOneWidget);
    expect(find.text('#KD-5090'), findsNothing);
    expect(find.text('1 pesanan ditampilkan'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('online-order-search')),
      '081234567810',
    );
    await tester.pumpAndSettle();

    expect(find.text('#KD-5091'), findsOneWidget);
    expect(find.text('#KD-5090'), findsNothing);
  });

  testWidgets('status filter shows only orders in the selected status', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(home: OrdersPage(initialOrders: _testOrders())),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(Key('order-filter-${OnlineOrderStatus.diproses.name}')),
    );
    await tester.pumpAndSettle();

    expect(find.text('2 pesanan ditampilkan'), findsOneWidget);
    expect(find.text('#KD-5089'), findsOneWidget);
    expect(find.text('#KD-5091'), findsNothing);
  });

  testWidgets('drawer advances an order through every status with timestamps', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(home: OrdersPage(initialOrders: _testOrders())),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('order-detail-#KD-5091')));
    await tester.pumpAndSettle();
    expect(find.text('Pesanan #KD-5091'), findsOneWidget);
    expect(find.text('Online Order'), findsOneWidget);
    expect(find.text('Alur Pesanan'), findsOneWidget);
    expect(find.text('Catatan Driver'), findsOneWidget);
    expect(find.byKey(const Key('order-step-time-0')), findsOneWidget);

    await tester.tap(find.byKey(const Key('order-action-diproses')));
    await tester.pumpAndSettle();
    expect(find.text('Terima pesanan?'), findsOneWidget);
    expect(find.text('Menunggu Konfirmasi · 2'), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirm-order-transition')));
    await tester.pumpAndSettle();
    expect(find.text('Menunggu Konfirmasi · 1'), findsOneWidget);
    expect(find.text('Diproses · 3'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('order-step-time-1'))).data,
      matches(RegExp(r'^\d{2}:\d{2}$')),
    );

    await tester.tap(find.byKey(const Key('order-action-diantar')));
    await tester.pumpAndSettle();
    expect(find.text('Diproses · 2'), findsOneWidget);
    expect(find.text('Diantar · 3'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('order-step-time-2'))).data,
      matches(RegExp(r'^\d{2}:\d{2}$')),
    );

    await tester.tap(find.byKey(const Key('order-action-selesai')));
    await tester.pumpAndSettle();
    expect(find.text('Diantar · 2'), findsOneWidget);
    expect(find.text('Selesai · 3'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('order-step-time-3'))).data,
      matches(RegExp(r'^\d{2}:\d{2}$')),
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('order-metric-3')),
        matching: find.text('3'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('reject action requires and records a reason', (tester) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(home: OrdersPage(initialOrders: _testOrders())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order-detail-#KD-5091')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('order-action-reject')));
    await tester.pumpAndSettle();
    expect(find.text('Tolak pesanan?'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('confirm-order-rejection')),
          )
          .onPressed,
      isNull,
    );

    await tester.enterText(
      find.byKey(const Key('rejection-reason-input')),
      'Stok menu habis',
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('confirm-order-rejection')),
          )
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.byKey(const Key('confirm-order-rejection')));
    await tester.pumpAndSettle();

    expect(find.text('Tolak pesanan?'), findsNothing);
    expect(find.text('Pesanan Ditolak'), findsOneWidget);
    expect(find.text('Stok menu habis'), findsOneWidget);
    expect(find.text('Ditolak / Dibatalkan'), findsAtLeastNWidgets(1));
    expect(find.text('Menunggu Konfirmasi · 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cashier confirms cash payment without changing order status', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(home: OrdersPage(initialOrders: [_scrollTestOrder()])),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order-detail-#TKT-116')));
    await tester.pumpAndSettle();

    expect(find.text('Tunai • Bayar di Kasir'), findsAtLeastNWidgets(1));
    await tester.tap(find.byKey(const Key('order-confirm-cash-payment')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-cash-payment')));
    await tester.pumpAndSettle();

    expect(find.text('Tunai • Lunas'), findsAtLeastNWidgets(1));
    expect(find.text('Menunggu Konfirmasi'), findsAtLeastNWidgets(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('drawer confirms kitchen slip printing with a snackbar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(home: OrdersPage(initialOrders: _testOrders())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order-detail-#KD-5091')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order-print-kitchen')));
    await tester.pump();

    expect(find.text('Struk dapur #KD-5091 siap dicetak.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('orders dashboard fits a narrow mobile viewport', (tester) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(home: OrdersPage(initialOrders: _testOrders())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pesanan Pelanggan Online'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('orders render as vertical order cards on narrow screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(home: OrdersPage(initialOrders: [_scrollTestOrder()])),
    );
    await tester.pumpAndSettle();
    final verticalScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Daftar Pesanan Pelanggan'),
      250,
      scrollable: verticalScrollable,
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('order-card-#TKT-116')),
      250,
      scrollable: verticalScrollable,
    );

    expect(find.byType(DataTable), findsNothing);
    expect(
      find.byKey(const Key('orders-table-horizontal-scroll')),
      findsNothing,
    );
    expect(find.byKey(const Key('order-card-#TKT-116')), findsOneWidget);
    expect(find.byKey(const Key('order-detail-#TKT-116')), findsOneWidget);
    expect(find.byKey(const Key('order-process-#TKT-116')), findsOneWidget);
    expect(find.text('Rp22.000'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const Key('order-card-#TKT-116'))).width,
      lessThanOrEqualTo(390),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide orders dashboard fits short landscape with four metrics', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(home: OrdersPage(initialOrders: _testOrders())),
    );
    await tester.pumpAndSettle();

    final metricTop = tester
        .getTopLeft(find.byKey(const Key('order-metric-0')))
        .dy;
    for (var index = 1; index < 4; index++) {
      expect(
        tester.getTopLeft(find.byKey(Key('order-metric-$index'))).dy,
        closeTo(metricTop, 0.1),
      );
    }
    expect(find.text('10 pesanan ditampilkan'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
