import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/data/models/admin_settings.dart';
import 'package:lapak_jajanan/features/admin/models/online_order_model.dart';
import 'package:lapak_jajanan/features/admin/orders_page.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('unconfigured page does not present demo orders as real data', (
    tester,
  ) async {
    _setLargeViewport(tester);
    await tester.pumpWidget(const MaterialApp(home: OrdersPage()));
    await tester.pumpAndSettle();

    expect(
      find.text('Supabase belum dikonfigurasi. Data pesanan tidak dimuat.'),
      findsOneWidget,
    );
    expect(find.text('Tidak ada pesanan yang cocok.'), findsNothing);
    expect(find.text('#KD-5089'), findsNothing);
    expect(find.text('#KD-5091'), findsNothing);
    expect(find.text('Coba lagi'), findsNothing);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('order-refresh')))
          .onPressed,
      isNull,
    );
  });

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
          startDriverAssignment: _successfulStart,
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

    await tester.tap(
      find.text('Ojek Tersedia • 6281234567890 • AB 1234 CD').last,
    );
    await tester.pumpAndSettle();

    expect(find.text('Nama Ojek'), findsOneWidget);
    expect(find.text('Ojek Tersedia'), findsWidgets);
    expect(
      find.text(
        'Penugasan tersimpan di Supabase. Kirim pesan WhatsApp secara manual.',
      ),
      findsOneWidget,
    );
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
          startDriverAssignment: _successfulStart,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('order-detail-#TKT-101')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order-driver-select')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.text('Ojek Tersedia • 6281234567890 • AB 1234 CD').last,
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('order-open-maps')), findsOneWidget);
    expect(find.text('Buka Lokasi Google Maps'), findsOneWidget);
  });

  testWidgets(
    'driver response acceptance is persisted before showing success',
    (tester) async {
      _setLargeViewport(tester);
      final drivers = _driverChoices();
      await tester.pumpWidget(
        MaterialApp(
          home: OrdersPage(
            loadOrders: () async => [_remoteOrder()],
            loadDrivers: () async => drivers,
            startDriverAssignment: _successfulStart,
            respondDriverAssignment: _successfulResponse,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('order-detail-#TKT-101')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('order-driver-select')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Ojek Tersedia • 6281234567890 • AB 1234 CD').last,
      );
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
        find.text('Status: TERIMA tersimpan di Supabase.'),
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

  testWidgets('failed assignment keeps success UI hidden and reuses its key', (
    tester,
  ) async {
    _setLargeViewport(tester);
    var attempts = 0;
    final idempotencyKeys = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: OrdersPage(
          loadOrders: () async => [_remoteOrder()],
          loadDrivers: () async => _driverChoices(),
          startDriverAssignment: (orderId, driverId, idempotencyKey) async {
            idempotencyKeys.add(idempotencyKey);
            attempts++;
            if (attempts == 1) throw StateError('RPC gagal');
            return _successfulStart(orderId, driverId, idempotencyKey);
          },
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

    const savedMessage =
        'Penugasan tersimpan di Supabase. Kirim pesan WhatsApp secara manual.';
    expect(find.text(savedMessage), findsNothing);
    expect(find.text('Status: Menunggu Respons'), findsNothing);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('order-open-driver-whatsapp')),
          )
          .onPressed,
      isNull,
    );
    expect(find.textContaining('Penugasan gagal:'), findsOneWidget);

    await tester.tap(find.byKey(const Key('order-driver-select')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.text('Ojek Tersedia • 6281234567890 • AB 1234 CD').last,
    );
    await tester.pumpAndSettle();

    expect(idempotencyKeys, hasLength(2));
    expect(idempotencyKeys.first, idempotencyKeys.last);
    expect(find.text('Status: Menunggu Respons'), findsOneWidget);
    expect(find.text(savedMessage), findsOneWidget);
  });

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
          startDriverAssignment: _successfulStart,
          respondDriverAssignment: _successfulResponse,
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
      find.text('Status: TOLAK tersimpan — pilih ojek pengganti.'),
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

  testWidgets('driver cancellation requires and records RPC success', (
    tester,
  ) async {
    _setLargeViewport(tester);
    String? cancelledAssignmentId;
    await tester.pumpWidget(
      MaterialApp(
        home: OrdersPage(
          loadOrders: () async => [_remoteOrder()],
          loadDrivers: () async => _driverChoices(),
          startDriverAssignment: _successfulStart,
          cancelDriverAssignment:
              (orderId, assignmentId, idempotencyKey) async {
                cancelledAssignmentId = assignmentId;
                return {'success': true, 'status': 'CANCELLED'};
              },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order-detail-#TKT-101')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order-driver-select')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.text('Ojek Tersedia • 6281234567890 • AB 1234 CD').last,
    );
    await tester.pumpAndSettle();
    final cancelButton = find.byKey(const Key('order-driver-cancel'));
    await tester.ensureVisible(cancelButton);
    await tester.tap(cancelButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-cancel-driver-assignment')));
    await tester.pumpAndSettle();

    expect(cancelledAssignmentId, '30000000-0000-4000-8000-000000000001');
    expect(
      find.text('Status: Assignment dibatalkan di Supabase.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('order-driver-cancel')), findsNothing);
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

    await tester.pumpWidget(
      MaterialApp(
        home: OrdersPage(
          loadOrders: () async => _demoOrdersWithIds(),
          loadDrivers: () async => const [],
        ),
      ),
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
      MaterialApp(
        home: OrdersPage(
          loadOrders: () async => _demoOrdersWithIds(),
          loadDrivers: () async => const [],
        ),
      ),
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
      MaterialApp(
        home: OrdersPage(
          loadOrders: () async => _demoOrdersWithIds(),
          loadDrivers: () async => const [],
          transitionOrderStatus: _successfulTransition,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final completedMetric = find.byKey(const Key('order-metric-3'));
    int completedMetricValue() => tester
        .widgetList<Text>(
          find.descendant(of: completedMetric, matching: find.byType(Text)),
        )
        .map((text) => int.tryParse(text.data ?? ''))
        .whereType<int>()
        .single;
    final initialCompletedCount = completedMetricValue();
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
    expect(completedMetricValue(), initialCompletedCount + 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reject action requires and records a reason', (tester) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: OrdersPage(
          loadOrders: () async => _demoOrdersWithIds(),
          loadDrivers: () async => const [],
          transitionOrderStatus: _successfulTransition,
        ),
      ),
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

  testWidgets('failed status RPC does not update the order locally', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: OrdersPage(
          loadOrders: () async => _demoOrdersWithIds(),
          loadDrivers: () async => const [],
          transitionOrderStatus:
              (orderId, status, rejectionReason, idempotencyKey) async {
                throw StateError('RPC gagal');
              },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order-detail-#KD-5091')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order-action-diproses')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-order-transition')));
    await tester.pumpAndSettle();

    expect(find.text('Menunggu Konfirmasi · 2'), findsOneWidget);
    expect(find.text('Diproses · 2'), findsOneWidget);
    expect(
      find.textContaining('Perubahan status gagal disimpan:'),
      findsOneWidget,
    );
  });

  testWidgets('drawer confirms kitchen slip printing with a snackbar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: OrdersPage(
          loadOrders: () async => _demoOrdersWithIds(),
          loadDrivers: () async => const [],
        ),
      ),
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
  id: '10000000-0000-4000-8000-000000000001',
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

List<OnlineOrder> _demoOrdersWithIds() {
  final orders = createDemoOnlineOrders();
  return [
    for (var index = 0; index < orders.length; index++)
      orders[index].copyWith(
        id: '10000000-0000-4000-8000-${index.toString().padLeft(12, '0')}',
      ),
  ];
}

List<OjekDriverSetting> _driverChoices() => [
  _driver(
    id: '20000000-0000-4000-8000-000000000001',
    name: 'Ojek Tersedia',
    whatsappNumber: '6281234567890',
    vehiclePlate: 'AB 1234 CD',
  ),
  _driver(
    id: '20000000-0000-4000-8000-000000000002',
    name: 'Ojek Pengganti',
    whatsappNumber: '6281111111111',
  ),
  _driver(
    id: '20000000-0000-4000-8000-000000000003',
    name: 'Ojek Offline',
    isOnline: false,
    isBusy: false,
  ),
  _driver(
    id: '20000000-0000-4000-8000-000000000004',
    name: 'Ojek Sibuk',
    isOnline: true,
    isBusy: true,
  ),
];

Future<Map<String, dynamic>> _successfulStart(
  String orderId,
  String driverId,
  String idempotencyKey,
) async => {
  'success': true,
  'assignment_id': '30000000-0000-4000-8000-000000000001',
};

Future<Map<String, dynamic>> _successfulResponse(
  String orderId,
  String driverId,
  String response,
  String idempotencyKey,
) async => {'success': true, 'status': response};

Future<Map<String, dynamic>> _successfulTransition(
  String orderId,
  String status,
  String? rejectionReason,
  String idempotencyKey,
) async => {'success': true, 'order_status': status};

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
