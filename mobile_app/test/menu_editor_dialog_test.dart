import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/data/models/menu_model.dart';
import 'package:lapak_jajanan/features/admin/menu_editor_dialog.dart';
import 'package:lapak_jajanan/features/admin/menu_editor_models.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('menu editor requires a category', (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const MenuEditorDialog(
                  menu: null,
                  categories: [],
                ),
              ),
              child: const Text('Buka editor'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Buka editor'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('menu-name')), 'Menu Uji');
    await tester.enterText(find.byKey(const Key('menu-price')), '10000');
    await tester.ensureVisible(find.byKey(const Key('save-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-menu')));
    await tester.pump();

    expect(find.text('Kategori menu wajib dipilih.'), findsOneWidget);
  });

  testWidgets('menu editor accepts and deduplicates database categories', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final menu = MenuEntry(
      id: 'menu-1',
      name: 'Pisang Goreng',
      description: '',
      category: 'Camilan & Gorengan',
      price: 12000,
      toppings: '',
      addons: const [],
      variationGroups: const [],
      choiceGroups: const [],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => MenuEditorDialog(
                  menu: menu,
                  categories: const [
                    MenuCategoryModel(
                      id: 'category-1',
                      name: 'Camilan & Gorengan',
                    ),
                    MenuCategoryModel(
                      id: 'category-2',
                      name: 'Camilan & Gorengan',
                    ),
                    MenuCategoryModel(id: 'category-3', name: 'Minuman'),
                  ],
                ),
              ),
              child: const Text('Buka editor'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Buka editor'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final dropdown = tester.widget<DropdownButton<String>>(
      find.byType(DropdownButton<String>),
    );
    expect(
      dropdown.items!
          .where((item) => item.value == 'Camilan & Gorengan')
          .length,
      1,
    );
  });
}
