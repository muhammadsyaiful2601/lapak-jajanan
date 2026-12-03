import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/app.dart';

void main() {
  testWidgets('Scaffold aplikasi admin menampilkan dashboard', (tester) async {
    // Viewport tinggi agar seluruh isi dashboard (termasuk pintasan)
    // terbangun tanpa perlu menggulir.
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(child: LapakJajananApp()));

    expect(find.text('Lapak Jajanan'), findsWidgets);
    expect(find.text('Dashboard Admin'), findsOneWidget);
    expect(find.byIcon(Icons.point_of_sale_outlined), findsWidgets);
    // Pintasan modul M2: jam operasional, ongkir, dan ojek (FR-A16, FR-A17).
    expect(find.text('Lokasi & Ojek'), findsOneWidget);
  });
}
