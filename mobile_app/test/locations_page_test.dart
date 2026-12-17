import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/features/admin/locations_page.dart';
import 'package:material_ui/material_ui.dart';

// ============================================================================
// Uji widget halaman Lokasi & Pengantaran (FR-A16, FR-A17): tab, data
// pratinjau, dan alur saklar status aktif lokasi.
// ============================================================================

void main() {
  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: LocationsPage()),
        ),
      ),
    );
  }

  testWidgets('empat tab dan data pratinjau ditampilkan', (tester) async {
    await pumpPage(tester);

    expect(find.text('Lokasi & Pengantaran'), findsOneWidget);
    expect(find.byType(TabBar), findsOneWidget);
    expect(find.byType(TabBarView), findsOneWidget);
    expect(find.text('Suara'), findsOneWidget);

    // Tab 1 — Lokasi (FR-A16).
    expect(find.text('Lokasi Utama'), findsOneWidget);
    expect(find.text('Pasar Kuliner'), findsOneWidget);
    expect(find.text('Buka 09.00 – 21.00'), findsOneWidget);
    expect(find.text('Buka 10.00 – 22.00'), findsOneWidget);
    expect(find.text('Menerima pesanan'), findsNWidgets(2));

    // Tab 2 — Ongkir (FR-A17).
    await tester.tap(find.text('Ongkir'));
    await tester.pumpAndSettle();
    expect(find.text('Zona 1 — Sekitar Lapak (0–1 km)'), findsOneWidget);
    expect(find.text('Rp 5.000'), findsOneWidget);
    expect(find.text('Rp 10.000'), findsOneWidget);

    // Tab 3 — Ojek (FR-A17).
    await tester.tap(find.text('Ojek'));
    await tester.pumpAndSettle();
    expect(find.text('Pak Budi'), findsOneWidget);
    expect(find.text('Mas Rian'), findsOneWidget);
    expect(find.text('6281234567890 • AB 1234 CD'), findsOneWidget);
    expect(find.text('Siap antar'), findsOneWidget);
    expect(find.text('Offline'), findsOneWidget);
  });

  testWidgets('saklar status aktif lokasi menyalakan/mematikan lokasi',
      (tester) async {
    await pumpPage(tester);

    final locationSwitch = find.byType(Switch).first;
    expect(tester.widget<Switch>(locationSwitch).value, isTrue);

    await tester.tap(locationSwitch);
    await tester.pumpAndSettle();

    expect(tester.widget<Switch>(locationSwitch).value, isFalse);
    expect(find.text('Tidak menerima pesanan'), findsOneWidget);
    expect(find.text('Lokasi Utama dinonaktifkan.'), findsOneWidget);
    // Status hasil hitung jam ikut berubah menjadi nonaktif.
    expect(find.text('Nonaktif'), findsOneWidget);
  });
}
