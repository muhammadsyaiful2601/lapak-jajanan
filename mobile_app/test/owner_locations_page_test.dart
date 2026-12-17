import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/features/owner/owner_locations_page.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('owner can open order sound settings', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: OwnerLocationsPage())),
    );

    await tester.tap(find.text('Suara'));
    await tester.pumpAndSettle();

    expect(find.text('Suara Notifikasi Pesanan'), findsOneWidget);
    expect(find.text('Pilih & Upload Audio'), findsOneWidget);
    expect(find.text('Tes Suara'), findsOneWidget);
    expect(find.text('Hapus / Reset ke Bawaan'), findsOneWidget);
  });

  testWidgets('owner can add a delivery zone from place settings', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: OwnerLocationsPage())),
    );

    await tester.tap(find.text('Ongkir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'Zona Uji');
    await tester.enterText(find.byType(TextField).at(1), '5000');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Zona Uji'), findsOneWidget);
    expect(find.text('Rp 5.000'), findsOneWidget);
  });
}
