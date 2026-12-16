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
        child: MaterialApp(home: Scaffold(body: LocationsPage())),
      ),
    );
  }

  testWidgets('tiga tab dan data pratinjau ditampilkan', (tester) async {
    await pumpPage(tester);

    expect(find.text('Lokasi & Pengantaran'), findsOneWidget);
    expect(find.byType(TabBar), findsOneWidget);
    expect(find.byType(TabBarView), findsOneWidget);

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

  testWidgets('saklar status aktif lokasi menyalakan/mematikan lokasi', (
    tester,
  ) async {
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

  testWidgets('menu Manajemen Ojek membuka daftar dan detail ojek', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: LocationsPage(showOjekOnly: true)),
        ),
      ),
    );

    expect(find.text('Manajemen Ojek'), findsOneWidget);
    expect(find.byType(TabBar), findsNothing);
    expect(find.text('Pak Budi'), findsOneWidget);
    expect(find.text('Siap antar'), findsOneWidget);

    await tester.tap(find.byKey(const Key('ojek-detail-demo-ojek-1')));
    await tester.pumpAndSettle();

    expect(find.text('Detail Ojek'), findsOneWidget);
    expect(find.text('6281234567890'), findsOneWidget);
    expect(find.text('AB 1234 CD'), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);
  });

  testWidgets('halaman Manajemen Ojek tampil pada layar sempit dan lebar', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final size in [const Size(320, 800), const Size(1200, 800)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(body: LocationsPage(showOjekOnly: true)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('nomor kendaraan wajib divalidasi sebelum menyimpan ojek', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: LocationsPage(showOjekOnly: true)),
        ),
      ),
    );

    await tester.tap(find.text('Tambah'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Ojek Baru');
    await tester.enterText(find.byType(TextField).at(1), '6281234567890');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Nomor kendaraan wajib diisi.'), findsOneWidget);
    expect(find.text('Tambah Ojek'), findsOneWidget);
  });

  testWidgets('data ojek dapat ditambah dan diedit', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: LocationsPage(showOjekOnly: true)),
        ),
      ),
    );

    await tester.tap(find.text('Tambah'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Ojek Baru');
    await tester.enterText(find.byType(TextField).at(1), '6281234567899');
    await tester.enterText(find.byType(TextField).at(2), 'B 9999 CD');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Ojek Baru'), findsOneWidget);
    expect(find.text('6281234567899 • B 9999 CD'), findsOneWidget);

    await tester.tap(find.byTooltip('Edit ojek').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Pak Budi Baru');
    await tester.enterText(find.byType(TextField).at(1), '6281234567891');
    await tester.enterText(find.byType(TextField).at(2), 'AB 1111 CD');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Pak Budi Baru'), findsOneWidget);
    expect(find.text('6281234567891 • AB 1111 CD'), findsOneWidget);
  });

  testWidgets('hapus ojek memerlukan konfirmasi', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(body: LocationsPage(showOjekOnly: true)),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Hapus ojek').first);
    await tester.pumpAndSettle();
    expect(find.text('Hapus ojek "Pak Budi"?'), findsOneWidget);

    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.text('Pak Budi'), findsOneWidget);

    await tester.tap(find.byTooltip('Hapus ojek').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Pak Budi'), findsNothing);
  });
}
