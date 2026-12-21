import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/features/pos/dialogs/pos_dialogs.dart';
import 'package:lapak_jajanan/features/pos/models/pos_models.dart';
import 'package:lapak_jajanan/features/pos/pos_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  // Riwayat transaksi POS memakai shared_preferences; di widget test plugin
  // platform tidak tersedia sehingga dipakai penyimpanan in-memory.
  // Counter disetel agar nomor transaksi POS deterministik (mulai 0045) dan
  // data demo tidak ikut disemai.
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'pos_transactions_counter_v1': 45,
      'pos_transactions_seeded_v1': true,
    });
  });

  test('PosCartItem includes variation and topping prices in totals', () {
    final menu = _menuFixture();
    final cartItem = PosCartItem(
      menu: menu,
      selectedVariations: {
        'Jenis Mie': menu.requiredVariations[0].options.first,
        'Level Pedas': menu.requiredVariations[1].options.first,
      },
      toppings: [menu.optionalToppings.first],
      quantity: 2,
    );

    expect(cartItem.totalToppingPrice, 3000);
    expect(cartItem.unitPrice, 31000);
    expect(cartItem.total, 62000);
  });

  testWidgets('POS search filters menu and top bar shows status and counts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: PosPage())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Terminal POS #01'), findsOneWidget);
    expect(find.text('ONLINE'), findsOneWidget);
    expect(find.text('F1'), findsNothing);
    expect(find.byKey(const Key('pos-shortcut-badges')), findsNothing);
    expect(find.text('Cari menu atau SKU...'), findsOneWidget);
    final allMenuChip = tester.widget<ChoiceChip>(
      find.byKey(const Key('pos-category-Semua Menu')),
    );
    expect((allMenuChip.label as Text).data, 'Semua Menu  0');

    await tester.enterText(find.byType(TextField).first, 'Bakmie Spesial');
    await tester.pumpAndSettle();

    expect(find.text('Bakmie Spesial Komplit'), findsNothing);
    expect(find.text('Dimsum Mentai'), findsNothing);
  });

  testWidgets('POS customization requires each required variation', (
    tester,
  ) async {
    final menu = _menuFixture();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PosCustomizeDialog(item: menu)),
      ),
    );
    await tester.pumpAndSettle();

    var addButton = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Tambahkan ke Keranjang (Rp28.000)'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(addButton.onPressed, isNull);

    await tester.tap(find.text('Mie Karet'));
    await tester.pumpAndSettle();
    addButton = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Tambahkan ke Keranjang (Rp28.000)'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(addButton.onPressed, isNull);

    await tester.tap(find.text('Lvl 0 Tidak Pedas'));
    await tester.pumpAndSettle();
    addButton = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Tambahkan ke Keranjang (Rp28.000)'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(addButton.onPressed, isNotNull);

    final customizationList = find.byType(ListView).first;
    await tester.drag(customizationList, const Offset(0, -350));
    await tester.pumpAndSettle();
    final toppingTile = find.ancestor(
      of: find.text('Ekstra Saus Mentai Torched'),
      matching: find.byType(CheckboxListTile),
    );
    expect(toppingTile, findsOneWidget);
    await tester.tap(toppingTile);
    await tester.pumpAndSettle();
    expect(find.text('Tambahkan ke Keranjang (Rp31.000)'), findsOneWidget);

    await tester.drag(customizationList, const Offset(0, -350));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.byIcon(Icons.add),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tambahkan ke Keranjang (Rp62.000)'), findsOneWidget);

    final minusButton = find.descendant(
      of: find.byType(Dialog),
      matching: find.byIcon(Icons.remove),
    );
    await tester.tap(minusButton);
    await tester.pumpAndSettle();
    await tester.tap(minusButton);
    await tester.pumpAndSettle();
    expect(find.text('Tambahkan ke Keranjang (Rp31.000)'), findsOneWidget);
  });

  testWidgets('MenuCard customization merges identical cart selections', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: PosPage(initialMenus: _layoutMenus())),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> addMentaiWithSameSelection() async {
      await tester.tap(find.text('Dimsum Mentai').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keju Mozzarella'));
      await tester.enterText(find.byType(TextField).last, 'Saus dipisah');
      await tester.tap(find.text('Tambahkan ke Keranjang (Rp24.000)'));
      await tester.pumpAndSettle();
    }

    Future<void> addMentaiWithDifferentSelection() async {
      await tester.tap(find.text('Dimsum Mentai').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ekstra Saus Mentai'));
      await tester.enterText(find.byType(TextField).last, 'Jangan tambah saus');
      await tester.tap(find.text('Tambahkan ke Keranjang (Rp23.000)'));
      await tester.pumpAndSettle();
    }

    await addMentaiWithSameSelection();
    await addMentaiWithSameSelection();
    await addMentaiWithDifferentSelection();

    await tester.tap(find.byKey(const Key('pos-cart-bar-button')));
    await tester.pumpAndSettle();
    expect(find.text('Rp24.000 / porsi'), findsOneWidget);
    expect(find.text('3 item • Rp71.000'), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('Rp23.000 / porsi'),
      find.byType(ListView).last,
      const Offset(0, -180),
    );
    expect(find.text('Rp23.000 / porsi'), findsOneWidget);
    expect(find.text('Catatan: Saus dipisah'), findsOneWidget);
    expect(find.text('Catatan: Jangan tambah saus'), findsOneWidget);
    expect(find.text('3 item • Rp71.000'), findsOneWidget);
  });

  testWidgets('POS cart shows table details and live cash change', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: PosPage(initialMenus: _layoutMenus())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dimsum Mentai').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambahkan ke Keranjang (Rp20.000)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos-cart-bar-button')));
    await tester.pumpAndSettle();

    expect(find.text('ANTRIAN AKTIF'), findsOneWidget);
    expect(find.text('Transaksi Baru #0045'), findsOneWidget);
    expect(find.text('Meja 03'), findsOneWidget);
    final processButton = find.widgetWithText(FilledButton, 'PROSES TRANSAKSI');
    expect(tester.widget<FilledButton>(processButton).onPressed, isNull);

    await tester.enterText(find.byType(TextField).last, '1000');
    await tester.pumpAndSettle();
    expect(find.text('-Rp19.000'), findsOneWidget);
    expect(tester.widget<FilledButton>(processButton).onPressed, isNull);

    await tester.tap(find.text('Uang Pas'));
    await tester.pumpAndSettle();
    expect(find.text('Rp0'), findsOneWidget);
    expect(tester.widget<FilledButton>(processButton).onPressed, isNotNull);

    await tester.tap(find.text('Rp90.000'));
    await tester.pumpAndSettle();
    expect(find.text('Rp70.000'), findsOneWidget);

    await tester.tap(find.text('QRIS Instant [F9]'));
    await tester.pumpAndSettle();
    expect(find.text('Pratinjau QRIS Dinamis'), findsOneWidget);
    expect(find.text('Transaksi #0045 • Rp20.000'), findsOneWidget);
    expect(find.text('Menunggu Pembayaran'), findsOneWidget);

    final decreaseQuantity = find.byIcon(Icons.remove).first;
    await tester.ensureVisible(decreaseQuantity);
    await tester.tap(decreaseQuantity);
    await tester.pumpAndSettle();
    expect(
      find.text('Keranjang kosong. Pilih menu di sisi kiri.'),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(processButton).onPressed, isNull);
  });

  testWidgets('POS cart sheet fits a narrow mobile viewport', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: PosPage(initialMenus: _layoutMenus())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bakso Urat Spesial Jumbo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambahkan ke Keranjang (Rp180.000)'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pos-cart-bar')), findsOneWidget);
    await tester.tap(find.byKey(const Key('pos-cart-bar-button')));
    await tester.pumpAndSettle();

    expect(find.text('ANTRIAN AKTIF'), findsOneWidget);
    expect(find.text('Meja 03'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('POS mobile menu grid is compact, two-column, and not obscured', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    for (final size in const [
      Size(320, 640),
      Size(390, 844),
      Size(768, 1024),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: PosPage(key: ValueKey(size), initialMenus: _layoutMenus()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('pos-shortcut-badges')), findsNothing);
      expect(find.text('F1'), findsNothing);
      expect(find.byIcon(Icons.menu), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byKey(const Key('pos-cart-bar')), findsNothing);
      expect(find.text('Cari menu atau SKU...'), findsOneWidget);

      final gridFinder = find.byKey(const Key('pos-menu-grid'));
      expect(gridFinder, findsOneWidget);
      final grid = tester.widget<GridView>(gridFinder);
      final delegate =
          grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(delegate.crossAxisCount, 2);
      expect(delegate.mainAxisExtent, lessThanOrEqualTo(200));
      expect(
        (grid.padding as EdgeInsets?)?.bottom ?? 0,
        greaterThanOrEqualTo(12),
      );

      final title = tester.widget<Text>(
        find.text('Bakso Urat Spesial Jumbo').first,
      );
      expect(title.maxLines, 2);
      expect(title.overflow, TextOverflow.ellipsis);
      expect(find.text('Rp180.000'), findsWidgets);

      await tester.tap(find.text('Bakso Urat Spesial Jumbo').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tambahkan ke Keranjang (Rp180.000)'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('pos-cart-bar')), findsOneWidget);
      expect(find.text('1 item • Rp180.000'), findsOneWidget);
      final gridAfter = tester.widget<GridView>(
        find.byKey(const Key('pos-menu-grid')),
      );
      expect(
        (gridAfter.padding as EdgeInsets?)?.bottom ?? 0,
        greaterThanOrEqualTo(64),
      );
      final barBottom = tester.getBottomLeft(
        find.byKey(const Key('pos-cart-bar')),
      );
      expect(barBottom.dy, lessThanOrEqualTo(size.height));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('POS wide desktop keeps the cart panel beside a 4-column menu', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: PosPage(initialMenus: _layoutMenus())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cari menu atau SKU...'), findsOneWidget);
    expect(find.byKey(const Key('pos-cart-bar')), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('ANTRIAN AKTIF'), findsOneWidget);
    expect(find.text('PROSES TRANSAKSI'), findsOneWidget);

    final grid = tester.widget<GridView>(
      find.byKey(const Key('pos-menu-grid')),
    );
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 4);
    expect(tester.takeException(), isNull);
  });

  testWidgets('POS compact landscape pins payment controls without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: PosPage(initialMenus: _layoutMenus())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cari menu atau SKU...'), findsOneWidget);
    expect(find.text('ANTRIAN AKTIF'), findsOneWidget);
    expect(find.text('TOTAL TAGIHAN'), findsOneWidget);
    expect(find.text('PROSES TRANSAKSI'), findsOneWidget);
    expect(find.byKey(const Key('pos-cart-bar')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('QRIS checkout waits for simulated payment before receipt', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: PosPage(initialMenus: _layoutMenus())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dimsum Mentai').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambahkan ke Keranjang (Rp20.000)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos-cart-bar-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('QRIS Instant [F9]'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PROSES TRANSAKSI'));
    await tester.pumpAndSettle();

    expect(find.text('QRIS • GPN'), findsOneWidget);
    expect(find.text('Berlaku 04:00'), findsOneWidget);
    expect(
      find.widgetWithText(OutlinedButton, 'Menunggu Bayar'),
      findsOneWidget,
    );
    expect(find.text('Struk Transaksi • Thermal 80mm'), findsNothing);

    await tester.tap(find.text('Simulasi Berhasil / Lunas'));
    await tester.pumpAndSettle();
    expect(find.text('Struk Transaksi • Thermal 80mm'), findsOneWidget);
    expect(find.text('#TRX-POS-0045'), findsOneWidget);
    expect(find.text('QRIS DINAMIS'), findsOneWidget);
    expect(find.text('LUNAS BERHASIL'), findsOneWidget);
    expect(find.text('Cetak Struk (Thermal 80mm)'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.f2);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pos-cart-bar')), findsNothing);
    await tester.tap(find.text('Dimsum Mentai').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambahkan ke Keranjang (Rp20.000)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos-cart-bar-button')));
    await tester.pumpAndSettle();
    expect(find.text('Transaksi Baru #0046'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('expired QRIS checkout stays unpaid and keeps the cart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: PosPage(initialMenus: _layoutMenus())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dimsum Mentai').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambahkan ke Keranjang (Rp20.000)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos-cart-bar-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('QRIS Instant [F9]'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PROSES TRANSAKSI'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kedaluwarsa'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(OutlinedButton, 'Kedaluwarsa'), findsOneWidget);
    await tester.tap(find.text('Tutup'));
    await tester.pumpAndSettle();
    expect(find.text('QRIS DINAMIS'), findsNothing);
    expect(find.text('Transaksi Baru #0045'), findsOneWidget);
    expect(find.text('1 item • Rp20.000'), findsOneWidget);

    await tester.tap(find.text('PROSES TRANSAKSI'));
    await tester.pumpAndSettle();
    expect(find.text('QRIS • GPN'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('QRIS • GPN'), findsNothing);
    expect(find.text('1 item • Rp20.000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cash checkout shows payment details and print confirmation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: PosPage(initialMenus: _layoutMenus())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dimsum Mentai').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambahkan ke Keranjang (Rp20.000)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos-cart-bar-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Uang Pas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PROSES TRANSAKSI'));
    await tester.pumpAndSettle();

    expect(find.text('No. Nota'), findsOneWidget);
    expect(find.text('#TRX-POS-0045'), findsOneWidget);
    expect(find.text('Uang Diterima'), findsOneWidget);
    expect(find.text('Kembalian'), findsOneWidget);
    await tester.tap(find.text('Cetak Struk (Thermal 80mm)'));
    await tester.pump();
    expect(
      find.text('Struk siap dicetak ke printer thermal 80mm'),
      findsOneWidget,
    );

    await tester.tap(find.text('Transaksi Baru [F2]'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pos-cart-bar')), findsNothing);
    await tester.tap(find.text('Dimsum Mentai').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambahkan ke Keranjang (Rp20.000)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos-cart-bar-button')));
    await tester.pumpAndSettle();
    expect(find.text('Transaksi Baru #0046'), findsOneWidget);
    expect(find.text('1 item • Rp20.000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('POS keyboard shortcuts control search, payment, and cart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: PosPage(initialMenus: _layoutMenus())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dimsum Mentai').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambahkan ke Keranjang (Rp20.000)'));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.f9);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos-cart-bar-button')));
    await tester.pumpAndSettle();
    expect(find.text('Pratinjau QRIS Dinamis'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.f8);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos-cart-bar-button')));
    await tester.pumpAndSettle();
    expect(find.text('Diterima (Rp)'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.f4);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pos-cart-bar')), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.f2);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('pos-cart-bar')), findsNothing);
    await tester.tap(find.text('Dimsum Mentai').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambahkan ke Keranjang (Rp20.000)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pos-cart-bar-button')));
    await tester.pumpAndSettle();
    expect(find.text('Transaksi Baru #0046'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.f1);
    await tester.pumpAndSettle();
    final searchField = tester.widget<TextField>(find.byType(TextField).first);
    expect(searchField.focusNode?.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(searchField.focusNode?.hasFocus, isFalse);
    expect(tester.takeException(), isNull);
  });
}

PosMenuItem _menuFixture() => PosMenuItem(
  id: 'fixture-menu',
  name: 'Menu uji',
  description: '',
  category: 'Menu uji',
  basePrice: 28000,
  placeholderIcon: Icons.fastfood,
  requiredVariations: const [
    PosVariationGroup(
      name: 'Jenis Mie',
      options: [PosVariationOption(name: 'Mie Karet')],
    ),
    PosVariationGroup(
      name: 'Level Pedas',
      options: [PosVariationOption(name: 'Lvl 0 Tidak Pedas')],
    ),
  ],
  optionalToppings: const [
    PosTopping(name: 'Ekstra Saus Mentai Torched', price: 3000),
  ],
);

List<PosMenuItem> _layoutMenus() => const [
  PosMenuItem(
    id: 'layout-1',
    name: 'Bakso Urat Spesial Jumbo',
    description: 'Kuah sapi gurih dengan urat dan tetelan melimpah',
    category: 'Makanan',
    basePrice: 180000,
    placeholderIcon: Icons.ramen_dining,
    portionLabel: 'Porsi Jumbo',
  ),
  PosMenuItem(
    id: 'layout-2',
    name: 'Dimsum Mentai',
    description: 'Dimsum ayam dengan saus mentai torched',
    category: 'Dimsum',
    basePrice: 20000,
    placeholderIcon: Icons.dining,
    statusBadge: 'Favorit',
    optionalToppings: [
      PosTopping(name: 'Keju Mozzarella', price: 4000),
      PosTopping(name: 'Ekstra Saus Mentai', price: 3000),
    ],
  ),
  PosMenuItem(
    id: 'layout-3',
    name: 'Mie Pedas Level 5',
    description: 'Mie kenyal dengan bumbu pedas manis',
    category: 'Makanan',
    basePrice: 15000,
    placeholderIcon: Icons.lunch_dining,
  ),
  PosMenuItem(
    id: 'layout-4',
    name: 'Es Teh Manis Jumbo',
    description: 'Teh melati dingin dengan gula batu',
    category: 'Minuman',
    basePrice: 8000,
    placeholderIcon: Icons.local_cafe,
    isAvailable: false,
  ),
  PosMenuItem(
    id: 'layout-5',
    name: 'Pangsit Goreng',
    description: 'Pangsit renyah isi ayam cincang',
    category: 'Dimsum',
    basePrice: 12000,
    placeholderIcon: Icons.fastfood,
  ),
  PosMenuItem(
    id: 'layout-6',
    name: 'Es Jeruk Peras',
    description: 'Perasan jeruk segar tanpa pemanis',
    category: 'Minuman',
    basePrice: 10000,
    placeholderIcon: Icons.local_drink,
  ),
];
