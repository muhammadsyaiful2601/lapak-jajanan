import 'package:lapak_jajanan/core/logic/operational_logic.dart';

// ============================================================================
// Lapak Jajanan — Model modul M2: Admin Lokasi & Ojek
// Mencerminkan tabel `locations`, `store_settings`, dan `ojek_drivers`
// (FR-A16, FR-A17). `fromMap` menormalkan hasil PostgREST Supabase.
// ============================================================================

/// Model baris tabel `locations` — lokasi operasional (FR-A16).
class LocationSettings {
  const LocationSettings({
    required this.id,
    required this.name,
    this.address,
    this.latitude,
    this.longitude,
    required this.openTime,
    required this.closeTime,
    required this.isOpen,
    this.isDeleted = false,
  });

  factory LocationSettings.fromMap(Map<String, dynamic> map) {
    return LocationSettings(
      id: map['id'] as String,
      name: map['name'] as String? ?? '',
      address: map['address'] as String?,
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      openTime: _clockOrNull(map['open_time']) ?? '00:00',
      closeTime: _clockOrNull(map['close_time']) ?? '00:00',
      isOpen: map['is_open'] as bool? ?? false,
      isDeleted: map['is_deleted'] as bool? ?? false,
    );
  }

  final String id;
  final String name;
  final String? address;

  /// Koordinat latitude lokasi (opsional, diatur admin via map picker).
  final double? latitude;

  /// Koordinat longitude lokasi (opsional, diatur admin via map picker).
  final double? longitude;

  /// Jam buka `HH:mm` (kolom TIME `09:00:00` dinormalkan ke `09:00`).
  final String openTime;

  /// Jam tutup `HH:mm`.
  final String closeTime;

  /// Saklar status aktif yang diatur admin — bukan hasil hitung jam.
  final bool isOpen;

  /// Tandai lokasi yang dihapus (soft delete) — tidak muncul dalam daftar UI
  /// maupun pilihan pelanggan. Disimpan secara lokal saat server belum punya
  /// kolom `is_deleted`.
  final bool isDeleted;

  /// `true` bila koordinat GPS tersedia.
  bool get hasCoordinates => latitude != null && longitude != null;

  /// Tautan Google Maps dari koordinat yang tersimpan.
  String? get googleMapsUrl => hasCoordinates
      ? 'https://www.google.com/maps?q=$latitude,$longitude'
      : null;

  Map<String, dynamic> toMap() => <String, dynamic>{
    'name': name,
    'address': address,
    'latitude': latitude,
    'longitude': longitude,
    'open_time': openTime,
    'close_time': closeTime,
    'is_open': isOpen,
    if (isDeleted) 'is_deleted': true,
  };

  LocationSettings copyWith({
    String? name,
    String? address,
    bool clearAddress = false,
    double? latitude,
    double? longitude,
    bool clearCoordinates = false,
    String? openTime,
    String? closeTime,
    bool? isOpen,
    bool? isDeleted,
  }) {
    return LocationSettings(
      id: id,
      name: name ?? this.name,
      address: clearAddress ? null : address ?? this.address,
      latitude: clearCoordinates ? null : latitude ?? this.latitude,
      longitude: clearCoordinates ? null : longitude ?? this.longitude,
      openTime: openTime ?? this.openTime,
      closeTime: closeTime ?? this.closeTime,
      isOpen: isOpen ?? this.isOpen,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  /// Status buka/tutup hasil hitung jam operasional pada waktu [now].
  LocationOpenState openStateAt(DateTime now) => computeLocationOpenState(
    isEnabled: isOpen,
    openClock: openTime,
    closeClock: closeTime,
    now: now,
  );
}

/// Normalisasi nilai TIME Postgres (`09:00:00`) menjadi `HH:mm`.
String? _clockOrNull(Object? value) {
  final minutes = parseClockToMinutes(value?.toString() ?? '');
  return minutes == null ? null : formatMinutesToClock(minutes);
}

/// Model baris tabel `ojek_drivers` — ojek langganan (FR-A17).
class OjekDriverSetting {
  const OjekDriverSetting({
    required this.id,
    required this.name,
    required this.whatsappNumber,
    this.vehiclePlate,
    required this.isOnline,
    required this.isBusy,
  });

  factory OjekDriverSetting.fromMap(Map<String, dynamic> map) {
    return OjekDriverSetting(
      id: map['id'] as String,
      name: map['name'] as String? ?? '',
      whatsappNumber: map['whatsapp_number'] as String? ?? '',
      vehiclePlate: map['vehicle_plate'] as String?,
      isOnline: map['is_online'] as bool? ?? false,
      isBusy: map['is_busy'] as bool? ?? false,
    );
  }

  final String id;
  final String name;

  /// Format PRD: `6281234567890`.
  final String whatsappNumber;
  final String? vehiclePlate;

  /// Saklar Online/Offline dari admin.
  final bool isOnline;

  /// Status sibuk (diisi otomatis oleh alur dispatch di modul berikutnya).
  final bool isBusy;

  Map<String, dynamic> toMap() => <String, dynamic>{
    'name': name,
    'whatsapp_number': whatsappNumber,
    'vehicle_plate': vehiclePlate,
    'is_online': isOnline,
    'is_busy': isBusy,
  };

  OjekDriverSetting copyWith({bool? isOnline}) => OjekDriverSetting(
    id: id,
    name: name,
    whatsappNumber: whatsappNumber,
    vehiclePlate: vehiclePlate,
    isOnline: isOnline ?? this.isOnline,
    isBusy: isBusy,
  );

  /// Ketersediaan untuk penugasan: Offline / Siap antar / Sibuk.
  OjekAvailability get availability =>
      computeOjekAvailability(isOnline: isOnline, isBusy: isBusy);

  /// Tautan chat WhatsApp langsung ke ojek langganan.
  Uri get waLink => Uri.parse('https://wa.me/$whatsappNumber');
}

/// Pengaturan ongkir per kilometer dari tabel `store_settings` (singleton id=1).
/// Koordinat titik lapak diambil dari tabel `locations` (lokasi aktif), bukan dari sini.
class DeliverySettings {
  const DeliverySettings({
    required this.baseFee,
    required this.feePerKm,
    required this.distanceMultiplier,
    required this.maxKm,
    this.paymentGatewayEnabled = true,
    this.qrImageUrl,
  });

  /// Tarif 1 km pertama / minimum (Rp).
  final int baseFee;

  /// Tarif tiap km berikutnya (Rp/km).
  final int feePerKm;

  /// Faktor koreksi rute jalan dari Haversine.
  final double distanceMultiplier;

  /// Batas radius pengantaran maksimum (km).
  final double maxKm;

  /// Aktifkan gateway pembayaran (Midtrans QRIS). Jika false, tampilkan QR statis.
  final bool paymentGatewayEnabled;

  /// URL foto QRIS statis di Supabase Storage.
  final String? qrImageUrl;

  factory DeliverySettings.fromMap(Map<String, dynamic> map) {
    return DeliverySettings(
      baseFee: (map['delivery_base_fee'] as num?)?.toInt() ?? 2000,
      feePerKm: (map['delivery_fee_per_km'] as num?)?.toInt() ?? 2000,
      distanceMultiplier:
          (map['delivery_distance_multiplier'] as num?)?.toDouble() ?? 1.00,
      maxKm: (map['delivery_max_km'] as num?)?.toDouble() ?? 10.00,
      paymentGatewayEnabled:
          (map['payment_gateway_enabled'] as bool?) ?? true,
      qrImageUrl: map['qr_image_url'] as String?,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'delivery_base_fee': baseFee,
    'delivery_fee_per_km': feePerKm,
    'delivery_distance_multiplier': distanceMultiplier,
    'delivery_max_km': maxKm,
    'payment_gateway_enabled': paymentGatewayEnabled,
    'qr_image_url': qrImageUrl,
  };

  DeliverySettings copyWith({
    int? baseFee,
    int? feePerKm,
    double? distanceMultiplier,
    double? maxKm,
    bool? paymentGatewayEnabled,
    String? qrImageUrl,
    bool clearQrImageUrl = false,
  }) {
    return DeliverySettings(
      baseFee: baseFee ?? this.baseFee,
      feePerKm: feePerKm ?? this.feePerKm,
      distanceMultiplier: distanceMultiplier ?? this.distanceMultiplier,
      maxKm: maxKm ?? this.maxKm,
      paymentGatewayEnabled:
          paymentGatewayEnabled ?? this.paymentGatewayEnabled,
      qrImageUrl: clearQrImageUrl ? null : (qrImageUrl ?? this.qrImageUrl),
    );
  }
}
