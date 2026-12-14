import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/features/admin/categories_page.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('category dialog requires a name and returns trimmed input', (
    tester,
  ) async {
    String? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showDialog<String>(
                  context: context,
                  builder: (_) => const AddCategoryDialog(),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-category')));
    await tester.pumpAndSettle();
    expect(find.text('Nama kategori wajib diisi.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('category-name')),
      '  Minuman  ',
    );
    await tester.tap(find.byKey(const Key('save-category')));
    await tester.pumpAndSettle();

    expect(result, 'Minuman');
  });
}
