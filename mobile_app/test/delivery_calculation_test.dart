import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/core/logic/delivery_calculation.dart';
import 'package:lapak_jajanan/data/models/admin_settings.dart';

// ============================================================================
// Uji perhitungan ongkir otomatis per kilometer (FR-A17).
// ============================================================================

void main() {
  const settings = DeliverySettings(
    baseFee: 2000,
    feePerKm: 2000,
    distanceMultiplier: 1.0,
    maxKm: 10.0,
  );

  test('tarif 1 km pertama memakai baseFee', () {
    final result = calculateShippingFee(
      settings: settings,
      storeLat: -6.0,
      storeLng: 106.0,
      customerLat: -6.0,
      customerLng: 106.0,
    );

    expect(result.shippingFee, 2000);
    expect(result.distanceKm, 0);
    expect(result.isWithinMaxKm, isTrue);
    expect(result.error, isNull);
  });

  test('kilometer berikutnya dibulatkan ke atas', () {
    final result = calculateShippingFee(
      settings: settings,
      storeLat: -6.0,
      storeLng: 106.0,
      customerLat: -6.0,
      customerLng: 106.0 + 1.2 / 111.0,
    );

    expect(result.distanceKm, closeTo(1.2, 0.01));
    expect(result.shippingFee, 4000);
    expect(result.error, isNull);
  });

  test('jarak melebihi batas maksimal ditolak', () {
    final result = calculateShippingFee(
      settings: settings,
      storeLat: -6.0,
      storeLng: 106.0,
      customerLat: -6.0,
      customerLng: 106.0 + 11.0 / 111.0,
    );

    expect(result.isWithinMaxKm, isFalse);
    expect(result.shippingFee, 0);
    expect(result.error, contains('melebihi batas'));
  });
}
