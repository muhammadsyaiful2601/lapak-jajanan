import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/data/models/admin_settings.dart';
import 'package:lapak_jajanan/features/owner/owner_locations_page.dart';
import 'package:lapak_jajanan/features/owner/owner_settings_controller.dart';
import 'package:material_ui/material_ui.dart';

class _SeededOwnerSettingsController extends OwnerSettingsController {
  @override
  OwnerSettingsState build() {
    return const OwnerSettingsState(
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
          ownerSettingsProvider.overrideWith(
            _SeededOwnerSettingsController.new,
          ),
        ],
        child: const MaterialApp(home: OwnerLocationsPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('owner can open order sound settings', (tester) async {
    await pumpPage(tester);

    await tester.tap(find.text('Suara'));
    await tester.pumpAndSettle();

    expect(find.text('Suara Notifikasi Pesanan'), findsOneWidget);
    expect(find.text('Pilih & Upload Audio'), findsOneWidget);
    expect(find.text('Tes Suara'), findsOneWidget);
    expect(find.text('Hapus / Reset ke Bawaan'), findsOneWidget);
  });

  testWidgets('owner can save per-kilometer delivery settings', (tester) async {
    await pumpPage(tester);

    await tester.tap(find.text('Ongkir'));
    await tester.pumpAndSettle();

    expect(find.text('Pengaturan Ongkir per Kilometer'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
      '2.000',
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
      '2.000',
    );
    expect(find.text('Mode Perhitungan Ongkir'), findsNothing);
    expect(find.text('Zona & Tarif Ongkir'), findsNothing);

    await tester.enterText(find.byType(TextField).at(0), '3000');
    await tester.enterText(find.byType(TextField).at(1), '2500');
    await tester.tap(find.text('Simpan Pengaturan'));
    await tester.pumpAndSettle();

    expect(find.text('Pengaturan ongkir berhasil disimpan.'), findsOneWidget);
    expect(find.text('Rp 5.500'), findsOneWidget);
  });
}
