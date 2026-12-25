import 'dart:math';

import 'package:lapak_jajanan/data/models/admin_settings.dart';

/// Hasil perhitungan jarak dan ongkir pengantaran.
class DeliveryCalcResult {
  const DeliveryCalcResult({
    required this.distanceKm,
    required this.shippingFee,
    required this.isWithinMaxKm,
    required this.error,
  });

  /// Jarak dari lapak ke pelanggan dalam kilometer (setelah dikalikan multiplier).
  final double distanceKm;

  /// Nominal ongkir yang dikenakan (Rp).
  final int shippingFee;

  /// true bila jarak masih dalam batas delivery_max_km.
  final bool isWithinMaxKm;

  /// Pesan peringatan bila melebihi batas radius, null bila aman.
  final String? error;

  /// true bila pelanggan berhak gratis ongkir (jarak 0 / pickup).
  bool get isFree => shippingFee <= 0;
}

/// Rumus Haversine: jarak lintas besar antara dua titik koordinat dalam km.
double haversineDistanceKm({
  required double lat1,
  required double lng1,
  required double lat2,
  required double lng2,
}) {
  const earthRadiusKm = 6371.0;
  double toRad(double deg) => deg * pi / 180;

  final dLat = toRad(lat2 - lat1);
  final dLng = toRad(lng2 - lng1);
  final aLat1 = toRad(lat1);
  final aLat2 = toRad(lat2);

  final a =
      sin(dLat / 2) * sin(dLat / 2) +
      cos(aLat1) * cos(aLat2) * sin(dLng / 2) * sin(dLng / 2);

  return 2 * earthRadiusKm * asin(sqrt(a));
}

/// Hitung ongkir berdasarkan jarak (per km) dengan pembulatan ke atas (ceil).
///
/// Aturan:
///   jarak <= 1.0 km  -> baseFee
///   jarak > 1.0 km   -> baseFee + (ceil(jarak) - 1) * feePerKm
///
/// Jika baseFee == feePerKm, hasilnya kelipatan penuh (mis. 0.5 km = 2000,
/// 1.2 km = 4000, 2.8 km = 6000).
DeliveryCalcResult calculateShippingFee({
  required DeliverySettings settings,
  required double storeLat,
  required double storeLng,
  required double customerLat,
  required double customerLng,
}) {
  final rawDistance = haversineDistanceKm(
    lat1: storeLat,
    lng1: storeLng,
    lat2: customerLat,
    lng2: customerLng,
  );

  final distanceKm = rawDistance * settings.distanceMultiplier;

  if (distanceKm > settings.maxKm) {
    return DeliveryCalcResult(
      distanceKm: distanceKm,
      shippingFee: 0,
      isWithinMaxKm: false,
      error:
          'Jarak ${distanceKm.toStringAsFixed(1)} km melebihi batas pengantaran '
          '${settings.maxKm.toStringAsFixed(1)} km.',
    );
  }

  int shippingFee;
  if (distanceKm <= 1.0) {
    shippingFee = settings.baseFee;
  } else {
    shippingFee =
        settings.baseFee + (distanceKm.ceil() - 1) * settings.feePerKm;
  }

  return DeliveryCalcResult(
    distanceKm: distanceKm,
    shippingFee: shippingFee,
    isWithinMaxKm: true,
    error: null,
  );
}

/// Format jarak ke string ringkas, misalnya "1,2 km".
String formatDistanceKm(double distanceKm) =>
    '${distanceKm.toStringAsFixed(1).replaceFirst('.', ',')} km';
