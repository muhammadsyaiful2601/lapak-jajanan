import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/data/models/admin_settings.dart';
import 'package:lapak_jajanan/features/admin/models/online_order_model.dart';
import 'package:lapak_jajanan/features/admin/orders_page.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('remote loader shows loading then actual Supabase order', (
    tester,
  ) async {
    _setLargeViewport(tester);
    final completer = Completer<List<OnlineOrder>>();
    await tester.pumpWidget(
      MaterialApp(
        home: OrdersPage(
          loadOrders: () => completer.future,
          loadDrivers: () async => const [],
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete([_remoteOrder()]);
    await tester.pumpAndSettle();

    expect(find.text('#TKT-101'), findsOneWidget);
    expect(find.text('Pelanggan Supabase'), findsOneWidget);
  });

  testWidgets('remote loader handles empty state', (tester) async {
    _setLargeViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: OrdersPage(
          loadOrders: () async => const [],
          loadDrivers: () async => const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Tidak ada pesanan yang cocok.'), findsOneWidget);
  });

  testWidgets('remote loader handles error and retry', (tester) async {
    _setLargeViewport(tester);
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrdersPage(
            loadOrders: () async {
              attempts++;
              if (attempts == 1) {
                throw StateError('Koneksi gagal');
              }
              return [_remoteOrder()];
            },
            loadDrivers: () async => const [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pesanan gagal dimuat.'), findsOneWidget);
    await tester.tap(find.text('Coba lagi'));
    await tester.pumpAndSettle();

    expect(find.text('#TKT-101'), findsOneWidget);
  });

  testWidgets('delivery detail selects only online and available ojek', (
    tester,
  ) async {
    _setLargeViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: OrdersPage(
          loadOrders: () async => [_remoteOrder()],
          loadDrivers: () async => _driverChoices(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('order-detail-#TKT-101')));
    await tester.pumpAndSettle();

    final selector = find.byKey(const Key('order-driver-select'));
    expect(selector, findsOneWidget);
    final whatsappButton = find.byKey(const Key('order-open-driver-whatsapp'));
    expect(whatsappButton, findsOneWidget);
    expect(tester.widget<FilledButton>(whatsappButton).onPressed, isNull);
    expect(find.byKey(const Key('order-open-maps')), findsNothing);
    expect(
      tester.widget<DropdownButtonFormField<String>>(selector).initialValue,
      isNull,
    );

    await tester.tap(selector);
    await tester.pumpAndSettle();

    expect(
      find.text('Ojek Tersedia • 6281234567890 • AB 1234 CD'),
      findsOneWidget,
    );
    expect(find.text('Ojek Offline • 6289876543210'), findsNothing);
    expect(find.text('Ojek Sibuk • 6289876543210'), findsNothing);

    await tester.tap(find.text('Ojek Tersedia • 6281234567890 • AB 1234 CD'));
    await tester.pumpAndSettle();

    expect(find.text('Nama Ojek'), findsOneWidget);
    expect(find.text('Ojek Tersedia'), findsWidgets);
    expect(find.text('Pilihan belum disimpan ke pesanan.'), findsOneWidget);
    expect(find.text('Status: Menunggu Respons'), findsOneWidget);
    expect(find.byKey(const Key('order-driver-accept')), findsOneWidget);
    expect(find.byKey(const Key('order-driver-reject')), findsOneWidget);
    expect(tester.widget<FilledButton>(whatsappButton).onPressed, isNotNull);
    expect(find.text('Buka WhatsApp untuk mengirim'), findsOneWidget);
    expect(find.byKey(const Key('order-open-maps')), findsNothing);
  });

  testWidgets('delivery detail opens maps when GPS coordinates exist', (
    tester,
  ) async {
    _setLargeViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: OrdersPage(
          loadOrders: () async => [
            _remoteOrder(latitude: -6.2241, longitude: 106.8095),
          ],
          loadDrivers: () async => _driverChoices(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('order-detail-#TKT-101')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order-driver-select')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ojek Tersedia • 6281234567890 • AB 1234 CD'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('order-open-maps')), findsOneWidget);
    expect(find.text('Buka Lokasi Google Maps'), findsOneWidget);
  });

  testWidgets(
    'driver response acceptance is local and prevents double assignment',
    (tester) async {
      _setLargeViewport(tester);
      final drivers = _driverChoices();
      await tester.pumpWidget(
        MaterialApp(
          home: OrdersPage(
            loadOrders: () async => [_remoteOrder()],
            loadDrivers: () async => drivers,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('order-detail-#TKT-101')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('order-driver-select')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ojek Tersedia • 6281234567890 • AB 1234 CD'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('order-driver-accept')));
      await tester.pumpAndSettle();
      expect(find.text('Konfirmasi respons TERIMA?'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('order-driver-accept')))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('confirm-driver-response')));
      await tester.pumpAndSettle();

      expect(
        find.text('Status: TERIMA dicatat lokal — belum disimpan ke Supabase.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('order-driver-accept')), findsNothing);
      expect(find.byKey(const Key('order-driver-reject')), findsNothing);
      expect(
        tester
            .widget<DropdownButtonFormField<String>>(
              find.byKey(const Key('order-driver-select')),
            )
            .onChanged,
        isNull,
      );
      expect(drivers.first.isBusy, isFalse);
    },
  );

  testWidgets('driver rejection allows selecting a replacement', (
    tester,
  ) async {
    _setLargeViewport(tester);
    final drivers = _driverChoices();
    await tester.pumpWidget(
      MaterialApp(
        home: OrdersPage(
          loadOrders: () async => [_remoteOrder()],
          loadDrivers: () async => drivers,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('order-detail-#TKT-101')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order-driver-select')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ojek Tersedia • 6281234567890 • AB 1234 CD'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('order-driver-reject')));
    await tester.pumpAndSettle();
    expect(find.text('Konfirmasi respons TOLAK?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-driver-response')));
    await tester.pumpAndSettle();

    expect(
      find.text('Status: TOLAK dicatat lokal — pilih ojek pengganti.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('order-driver-accept')), findsNothing);
    expect(find.byKey(const Key('order-driver-reject')), findsNothing);
    expect(drivers.first.isBusy, isFalse);

    await tester.tap(find.byKey(const Key('order-driver-select')));
    await tester.pumpAndSettle();
    expect(
      find.text('Ojek Tersedia • 6281234567890 • AB 1234 CD'),
      findsOneWidget,
    );
    await tester.tap(find.text('Ojek Pengganti • 6281111111111'));
    await tester.pumpAndSettle();

    expect(find.text('Status: Menunggu Respons'), findsOneWidget);
    expect(find.byKey(const Key('order-driver-accept')), findsOneWidget);
    expect(find.byKey(const Key('order-driver-reject')), findsOneWidget);
  });

  testWidgets('pickup detail does not show ojek selection', (tester) async {
    _setLargeViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: OrdersPage(
          loadOrders: () async => [_remoteOrder(type: OnlineOrderType.pickup)],
          loadDrivers: () async => _driverChoices(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('order-detail-#TKT-101')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('order-driver-select')), findsNothing);
    expect(find.text('Pemilihan Ojek'), findsNothing);
    expect(find.byKey(const Key('order-driver-accept')), findsNothing);
    expect(find.byKey(const Key('order-driver-reject')), findsNothing);
  });

  testWidgets('delivery detail handles no available ojek', (tester) async {
    _setLargeViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: OrdersPage(
          loadOrders: () async => [_remoteOrder()],
          loadDrivers: () async => [
            _driver(
              id: 'offline',
              name: 'Ojek Offline',
              isOnline: false,
              isBusy: false,
            ),
            _driver(
              id: 'busy',
              name: 'Ojek Sibuk',
              isOnline: true,
              isBusy: true,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('order-detail-#TKT-101')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('order-driver-select')), findsNothing);
    expect(
      find.text('Tidak ada ojek online yang tersedia saat ini.'),
      findsOneWidget,
    );
  });

  testWidgets('online orders dashboard filters its live table by search', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: OrdersPage()));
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

    await tester.pumpWidget(const MaterialApp(home: OrdersPage()));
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

    await tester.pumpWidget(const MaterialApp(home: OrdersPage()));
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

    await tester.pumpWidget(const MaterialApp(home: OrdersPage()));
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

  testWidgets('drawer confirms kitchen slip printing with a snackbar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: OrdersPage()));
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

    await tester.pumpWidget(const MaterialApp(home: OrdersPage()));
    await tester.pumpAndSettle();

    expect(find.text('Pesanan Pelanggan Online'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

void _setLargeViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(1800, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

OnlineOrder _remoteOrder({
  OnlineOrderType? type,
  double? latitude,
  double? longitude,
}) => OnlineOrder(
  orderNumber: '#TKT-101',
  customerName: 'Pelanggan Supabase',
  whatsappNumber: '6281234567890',
  type: type ?? OnlineOrderType.delivery,
  address: 'Jl. Contoh No. 12',
  items: const [
    OnlineOrderItem(
      name: 'Pentol Kuah',
      quantity: 2,
      unitPrice: 20000,
      toppings: ['Extra pentol'],
      kitchenNote: 'Sambal dipisah',
    ),
  ],
  subtotalMenu: 47000,
  deliveryFee: 10000,
  pb1Amount: 4700,
  totalAmount: 61700,
  paymentMethod: OnlinePaymentMethod.qris,
  paymentStatus: OnlinePaymentStatus.lunas,
  status: OnlineOrderStatus.diproses,
  deliveryLatitude: latitude,
  deliveryLongitude: longitude,
  timestamps: StatusTimestamp(
    createdAt: DateTime.utc(2026, 12, 17, 10),
    confirmedAt: DateTime.utc(2026, 12, 17, 10, 2),
    processedAt: DateTime.utc(2026, 12, 17, 10, 3),
  ),
);

List<OjekDriverSetting> _driverChoices() => [
  _driver(
    id: 'available',
    name: 'Ojek Tersedia',
    whatsappNumber: '6281234567890',
    vehiclePlate: 'AB 1234 CD',
  ),
  _driver(
    id: 'replacement',
    name: 'Ojek Pengganti',
    whatsappNumber: '6281111111111',
  ),
  _driver(id: 'offline', name: 'Ojek Offline', isOnline: false, isBusy: false),
  _driver(id: 'busy', name: 'Ojek Sibuk', isOnline: true, isBusy: true),
];

OjekDriverSetting _driver({
  required String id,
  required String name,
  String whatsappNumber = '6289876543210',
  String? vehiclePlate,
  bool isOnline = true,
  bool isBusy = false,
}) => OjekDriverSetting(
  id: id,
  name: name,
  whatsappNumber: whatsappNumber,
  vehiclePlate: vehiclePlate,
  isOnline: isOnline,
  isBusy: isBusy,
);
