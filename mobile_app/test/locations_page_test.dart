import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/data/models/admin_settings.dart';
import 'package:lapak_jajanan/features/admin/admin_settings_controller.dart';
import 'package:lapak_jajanan/features/admin/locations_page.dart';
import 'package:material_ui/material_ui.dart';

// ============================================================================
// Uji widget halaman Lokasi & Pengantaran (FR-A16, FR-A17): tab, data
// pratinjau, dan alur saklar status aktif lokasi.
// ============================================================================

class _SeededAdminSettingsController extends AdminSettingsController {
  @override
  AdminSettingsState build() {
    return const AdminSettingsState(
      locations: [
        LocationSettings(
          id: 'loc-1',
          name: 'Lokasi Utama',
          address: 'Jl. Ahmad Yani No. 12',
          latitude: -6.175392,
          longitude: 106.827153,
          openTime: '09:00',
          closeTime: '21:00',
          isOpen: true,
        ),
        LocationSettings(
          id: 'loc-2',
          name: 'Pasar Kuliner',
          address: 'Jl. Diponegoro',
          latitude: -6.193,
          longitude: 106.822,
          openTime: '10:00',
          closeTime: '22:00',
          isOpen: true,
        ),
      ],
      drivers: [
        OjekDriverSetting(
          id: 'drv-1',
          name: 'Pak Budi',
          whatsappNumber: '6281234567890',
          vehiclePlate: 'AB 1234 CD',
          isOnline: true,
          isBusy: false,
        ),
        OjekDriverSetting(
          id: 'drv-2',
          name: 'Mas Rian',
          whatsappNumber: '6289876543210',
          isOnline: false,
          isBusy: false,
        ),
      ],
      deliverySettings: DeliverySettings(
        baseFee: 2000,
        feePerKm: 2000,
        distanceMultiplier: 1.00,
        maxKm: 10.00,
      ),
    );
  }
}

void main() {
  Future<void> pumpPage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminSettingsProvider.overrideWith(
            _SeededAdminSettingsController.new,
          ),
        ],
        child: const MaterialApp(home: Scaffold(body: LocationsPage())),
      ),
    );
    await tester.pumpAndSettle();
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

    // Tab 2 — Ongkir (FR-A17): hanya mode per kilometer.
    await tester.tap(find.text('Ongkir'));
    await tester.pumpAndSettle();
    expect(find.text('Pengaturan Ongkir per Kilometer'), findsOneWidget);
    expect(find.text('Tarif 1 km pertama / Minimum (Rp)'), findsOneWidget);
    expect(find.text('Tarif per km berikutnya (Rp)'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
      '2.000',
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
      '2.000',
    );
    expect(find.text('Simulasi Cepat'), findsOneWidget);
    expect(find.text('Rp 2.000'), findsWidgets);
    expect(find.text('Mode Perhitungan Ongkir'), findsNothing);
    expect(find.text('Zona & Tarif Ongkir'), findsNothing);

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

  testWidgets('admin dapat menyimpan pengaturan ongkir per kilometer', (
    tester,
  ) async {
    await pumpPage(tester);

    await tester.tap(find.text('Ongkir'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), '3000');
    await tester.enterText(find.byType(TextField).at(1), '2500');
    await tester.tap(find.text('Simpan Pengaturan'));
    await tester.pumpAndSettle();

    expect(find.text('Pengaturan ongkir berhasil disimpan.'), findsOneWidget);
    expect(find.text('Rp 5.500'), findsOneWidget);
  });
}
