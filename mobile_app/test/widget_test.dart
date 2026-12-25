import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/app.dart';
import 'package:lapak_jajanan/core/router/app_router.dart';
import 'package:lapak_jajanan/features/admin/catalog_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      publishableKey: 'test-publishable-key',
    );
  });

  // Riwayat transaksi POS memakai shared_preferences. Di lingkungan widget test
  // plugin platform tidak tersedia, jadi pakai penyimpanan in-memory agar data
  // riwayat selesai dimuat dan indikator loading tidak berputar terus.
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('aplikasi dibuka pada halaman pemilihan demo', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));

    expect(find.text('Pilih Halaman'), findsOneWidget);
    expect(find.byKey(const Key('login-admin-button')), findsOneWidget);
    expect(find.byKey(const Key('login-owner-button')), findsOneWidget);
  });

  testWidgets('Scaffold aplikasi admin menampilkan dashboard', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    appRouter.go('/');
    await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));

    expect(find.text('Portal Admin'), findsOneWidget);
    expect(find.text('Dashboard Admin'), findsOneWidget);
    expect(find.text('Ringkasan operasional hari ini'), findsOneWidget);
    expect(find.text('Lokasi Buka'), findsOneWidget);
    expect(find.text('Ojek Online'), findsOneWidget);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byIcon(Icons.point_of_sale_outlined), findsWidgets);
  });

  testWidgets('Halaman admin baru dapat dibuka melalui rute', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));

    const pages = {
      '/admin/menu': 'Katalog & Pengelolaan Menu',
      '/admin/categories': 'Kategori Menu',
      '/admin/toppings': 'Variasi & Topping Menu',
      '/admin/locations': 'Lokasi & Pengantaran',
      '/admin/transactions': 'Riwayat Transaksi',
      '/admin/pos-history': 'Riwayat Kasir POS',
    };

    for (final entry in pages.entries) {
      appRouter.go(entry.key);
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget, reason: entry.key);
    }

    appRouter.go('/');
    await tester.pumpAndSettle();
  });

  testWidgets('Halaman lokasi menampilkan tab lokasi, ongkir, dan ojek', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    appRouter.go('/admin/locations');
    await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));
    await tester.pumpAndSettle();

    expect(find.text('Lokasi & Pengantaran'), findsOneWidget);
    expect(find.text('Status Buka/Tutup dihitung otomatis'), findsOneWidget);

    await tester.tap(find.text('Ongkir'));
    await tester.pumpAndSettle();
    expect(find.text('Pengaturan Ongkir per Kilometer'), findsOneWidget);
    expect(find.text('Mode Perhitungan Ongkir'), findsNothing);

    await tester.tap(find.text('Ojek'));
    await tester.pumpAndSettle();
    expect(find.text('Ojek Langganan'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Dashboard desktop memakai NavigationRail adaptif', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    appRouter.go('/');
    await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));
    await tester.pumpAndSettle();

    expect(find.text('Dashboard Admin'), findsOneWidget);
    expect(find.text('Portal Admin'), findsOneWidget);
    expect(find.text('Dashboard Owner'), findsNothing);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.byTooltip('Navigasi lainnya'));
    await tester.pumpAndSettle();
    expect(find.text('Variasi & Topping'), findsOneWidget);
    expect(find.text('Lokasi & Jam Buka'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Header desktop responsif dan halaman pesanan dapat dibuka', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1124, 768);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    appRouter.go('/');
    await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    appRouter.go('/admin/orders');
    await tester.pumpAndSettle();
    expect(find.text('Pesanan Pelanggan Online'), findsOneWidget);
    expect(
      find.text('Live Order Feed Aktif • Auto-Refresh 15s'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  const responsiveViewports = [
    Size(320, 640),
    Size(390, 844),
    Size(768, 1024),
    Size(800, 480),
    Size(1024, 768),
  ];
  const responsiveRoutes = ['/admin/menu', '/admin/orders', '/pos'];

  for (final viewport in responsiveViewports) {
    testWidgets('Halaman utama tetap muat pada $viewport', (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      appRouter.go('/');
      await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull, reason: '/ at $viewport');

      for (final route in responsiveRoutes.skip(1)) {
        appRouter.go(route);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull, reason: '$route at $viewport');
      }
    });
  }

  testWidgets('Laporan owner responsif di ponsel dan tablet', (tester) async {
    const viewports = [
      Size(320, 640),
      Size(390, 844),
      Size(768, 1024),
      Size(1024, 768),
    ];
    const reports = {
      'Laporan Penjualan': 'Laporan Penjualan & Pendapatan Usaha',
      'Laporan Transaksi': 'Laporan Seluruh Transaksi Penjualan',
      'Laporan Metode Pembayaran': 'Laporan Metode Pembayaran',
      'Laporan Jenis Pesanan':
          'Laporan Komparasi Jenis Pesanan (Delivery vs Pickup)',
    };

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final viewport in viewports) {
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      appRouter.go('/owner');
      await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));
      await tester.pumpAndSettle();

      for (final entry in reports.entries) {
        if (viewport.width < 1024) {
          await tester.tap(find.byIcon(Icons.menu_rounded));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text(entry.key));
        await tester.pumpAndSettle();
        expect(find.text(entry.value), findsWidgets, reason: entry.key);
        expect(tester.takeException(), isNull, reason: '$entry at $viewport');
      }
    }
  });

  testWidgets('Monitoring Owner tampil responsif dan memakai portal Owner', (
    tester,
  ) async {
    const viewports = [
      Size(320, 640),
      Size(390, 844),
      Size(768, 1024),
      Size(1440, 1000),
    ];

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final viewport in viewports) {
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      appRouter.go('/owner/monitoring');
      await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));
      await tester.pumpAndSettle();

      expect(
        find.text('Monitoring Performa Operasional & Biaya Pengantaran'),
        findsOneWidget,
        reason: '$viewport',
      );
      expect(find.text('LAPORAN FINANSIAL & OPERASIONAL'), findsOneWidget);
      expect(find.text('Mode Pemilik (Read-Only Analitik)'), findsOneWidget);
      expect(find.text('Segarkan Data'), findsOneWidget);
      expect(find.text('Reset Filter'), findsOneWidget);
      expect(find.text('Portal Admin'), findsNothing);
      expect(tester.takeException(), isNull, reason: '$viewport');
    }
  });

  testWidgets('Baris audit membuka rincian transaksi read-only di mobile', (
    tester,
  ) async {
    _useMobileViewport(tester);
    appRouter.go('/owner/monitoring');
    await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));
    await tester.pumpAndSettle();

    final transactionId = find.textContaining('#KD-').first;
    await tester.ensureVisible(transactionId);
    await tester.tap(transactionId);
    await tester.pumpAndSettle();

    expect(find.text('Detail Audit Transaksi'), findsOneWidget);
    expect(find.text('Subtotal Menu'), findsOneWidget);
    expect(find.text('Pajak PB1 (10%)'), findsOneWidget);
    expect(find.text('Mode Pemilik (Read-Only)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Filter katalog rata kiri dan kartu ringkasan responsif', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    appRouter.go('/admin/menu');
    await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));
    await tester.pumpAndSettle();

    expect(
      tester.getSize(find.byKey(const Key('catalog-metric-total'))).width,
      greaterThan(250),
    );
    expect(find.text('Semua'), findsOneWidget);
    expect(find.text('Semua status'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Katalog mengisi layar landscape pendek tanpa overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: CatalogPage()));
    await tester.pumpAndSettle();

    expect(find.text('Katalog & Pengelolaan Menu'), findsOneWidget);
    expect(find.byKey(const Key('catalog-metric-total')), findsOneWidget);
    expect(find.text('Daftar menu'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Baris kategori mengisi kolom dan rata dengan kolom pencarian', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    appRouter.go('/admin/categories');
    await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));
    await tester.pumpAndSettle();

    final searchLeft = tester
        .getTopLeft(find.byKey(const Key('category-search')))
        .dx;
    final row = find.byKey(const Key('category-row-Makanan Berat'));
    expect(tester.getSize(row).width, greaterThan(600));
    expect(tester.getTopLeft(row).dx, closeTo(searchLeft, 8));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Editor menu mengelola variasi dan grup pilihan di mobile', (
    tester,
  ) async {
    _useMobileViewport(tester);
    appRouter.go('/admin/menu');
    await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tambah Menu Baru'));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Menu'), findsOneWidget);
    expect(find.byKey(const Key('menu-name')), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('pick-menu-photo'))).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const Key('menu-availability'))).dy,
      ),
    );
    expect(
      tester.getTopLeft(find.byKey(const Key('menu-availability'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('menu-name'))).dy),
    );
    expect(find.byKey(const Key('pick-menu-photo')), findsOneWidget);
    expect(find.byKey(const Key('menu-image-url')), findsNothing);
    await tester.enterText(find.byKey(const Key('menu-name')), 'Menu Uji');
    await tester.enterText(find.byKey(const Key('menu-price')), '12000');
    await _hideKeyboard(tester);

    await tester.ensureVisible(find.byKey(const Key('add-variation')));
    await tester.tap(find.byKey(const Key('add-variation')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('variation-name')), 'Ukuran');
    await _hideKeyboard(tester);
    await tester.tap(find.byKey(const Key('add-variation-option')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('option-name')), 'Large');
    await tester.enterText(find.byKey(const Key('option-price')), '5000');
    await tester.tap(find.text('Opsi tersedia'));
    await _hideKeyboard(tester);
    await tester.tap(find.byKey(const Key('save-option')));
    await tester.pumpAndSettle();
    expect(find.text('Habis'), findsOneWidget);
    await tester.tap(find.byKey(const Key('save-variation')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('variation-group-Ukuran')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('add-choice-group')));
    await tester.tap(find.byKey(const Key('add-choice-group')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('choice-group-name')),
      'Pilih topping',
    );
    await _hideKeyboard(tester);
    await tester.tap(find.byKey(const Key('choice-kind')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Opsional').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('choice-maximum')), '3');
    await _hideKeyboard(tester);
    await tester.tap(find.byKey(const Key('add-choice-option')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('option-name')), 'Telur');
    await tester.enterText(find.byKey(const Key('option-price')), '5000');
    await _hideKeyboard(tester);
    await tester.tap(find.byKey(const Key('save-option')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-choice-group')));
    await tester.pumpAndSettle();
    expect(find.text('Opsional, maksimal 3 pilihan'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('save-menu')));
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('menu-name')))
          .controller!
          .text,
      'Menu Uji',
    );
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('menu-price')))
          .controller!
          .text,
      '12.000',
    );
    await tester.tap(find.byKey(const Key('save-menu')));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(
      find.text('Menu Uji'),
      find.byKey(const Key('catalog-scroll-view')),
      const Offset(0, -300),
    );
    expect(find.text('Menu Uji'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Add-on dapat dibuat dan dikelola terpisah per menu', (
    tester,
  ) async {
    _useMobileViewport(tester);
    appRouter.go('/admin/menu');
    await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));
    await tester.pumpAndSettle();

    final editBaksoMenu = find.byTooltip('Edit menu Mie Ayam Bakso');
    await _scrollCatalogItemIntoView(tester, editBaksoMenu);
    await tester.tap(editBaksoMenu);
    await tester.pumpAndSettle();
    final baksoSwitch = find.byKey(const Key('addon-availability-extra-bakso'));
    await tester.ensureVisible(baksoSwitch);
    await tester.tap(baksoSwitch);
    await tester.pumpAndSettle();
    final baksoCard = find.byKey(const Key('menu-addon-extra-bakso'));
    expect(
      find.descendant(of: baksoCard, matching: find.text('Habis')),
      findsOneWidget,
    );
    await tester.tap(baksoSwitch);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: baksoCard, matching: find.text('Habis')),
      findsNothing,
    );
    expect(find.text('Gunakan add-on tersimpan'), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('add-addon')));
    await tester.tap(find.byKey(const Key('add-addon')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('addon-name')), 'Telur');
    await tester.enterText(find.byKey(const Key('addon-price')), '5000');
    await _hideKeyboard(tester);
    await tester.tap(find.byKey(const Key('save-addon')));
    await tester.pumpAndSettle();
    expect(find.text('Telur'), findsWidgets);

    await tester.tap(find.byTooltip('Edit add-on Telur'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('addon-name')), 'Telur Rebus');
    await tester.enterText(find.byKey(const Key('addon-price')), '6000');
    await _hideKeyboard(tester);
    await tester.tap(find.byKey(const Key('save-addon')));
    await tester.pumpAndSettle();
    expect(find.text('Telur Rebus'), findsWidgets);

    await tester.tap(find.byTooltip('Hapus add-on Telur Rebus'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('save-menu')));
    await tester.tap(find.byKey(const Key('save-menu')));
    await tester.pumpAndSettle();
    final editPentolMenu = find.byTooltip('Edit menu Pentol Kuah Pedas');
    await _scrollCatalogItemIntoView(tester, editPentolMenu);
    await tester.tap(editPentolMenu);
    await tester.pumpAndSettle();
    expect(find.text('Telur Rebus'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

void _useMobileViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _hideKeyboard(WidgetTester tester) async {
  tester.testTextInput.hide();
  await tester.pumpAndSettle();
}

Future<void> _scrollCatalogItemIntoView(
  WidgetTester tester,
  Finder item,
) async {
  final viewport = find.byKey(const Key('catalog-scroll-view'));
  for (var attempt = 0; attempt < 8; attempt++) {
    if (item.evaluate().isEmpty) {
      await tester.drag(viewport, const Offset(0, -400));
      await tester.pumpAndSettle();
      continue;
    }
    final itemRect = tester.getRect(item);
    final viewportRect = tester.getRect(viewport);
    if (itemRect.top >= viewportRect.top &&
        itemRect.bottom <= viewportRect.bottom) {
      return;
    }
    final direction = itemRect.bottom > viewportRect.bottom ? -1.0 : 1.0;
    await tester.drag(viewport, Offset(0, direction * 400));
    await tester.pumpAndSettle();
  }
  expect(item.evaluate(), isNotEmpty, reason: 'Catalog item should be built.');
  expect(tester.getRect(item).overlaps(tester.getRect(viewport)), isTrue);
}
