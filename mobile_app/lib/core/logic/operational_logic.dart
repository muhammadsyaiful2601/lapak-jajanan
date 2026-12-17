// ============================================================================
// Lapak Jajanan — Logika murni modul M2: Admin Lokasi & Ojek
// Cakupan: jam operasional lokasi (FR-A16) serta tarif ongkir dan status
// ojek langganan (FR-A17). Sengaja tanpa dependensi UI agar mudah diuji
// dari `test/operational_logic_test.dart`.
// ============================================================================

/// Status operasional lokasi terhadap waktu sekarang.
enum LocationOpenState {
  /// Saklar status aktif dimatikan admin — lokasi tutup terlepas dari jam.
  disabled,

  /// Lokasi aktif, tetapi waktu sebelum jam buka.
  beforeOpening,

  /// Lokasi aktif dan berada di dalam rentang jam buka
  /// (inklusif jam buka, eksklusif jam tutup).
  open,

  /// Lokasi aktif, tetapi sudah melewati jam tutup.
  closedForToday,
}

/// Ubah jam `HH:mm` (atau `HH:mm:ss` dari kolom TIME Postgres) menjadi
/// menit sejak tengah malam. Mengembalikan `null` bila format tidak valid.
int? parseClockToMinutes(String clock) {
  final parts = clock.trim().split(':');
  if (parts.length < 2) return null;
  final hour = int.tryParse(parts[0].trim());
  final minute = int.tryParse(parts[1].trim());
  if (hour == null || minute == null) return null;
  if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
  return hour * 60 + minute;
}

/// Format menit sejak tengah malam kembali ke string `HH:mm`.
String formatMinutesToClock(int minutes) {
  final normalized = minutes % (24 * 60);
  final hour = normalized ~/ 60;
  final minute = normalized % 60;
  return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

/// Tampilan jam gaya Indonesia: `09:00` → `09.00` (sesuai contoh di PRD).
String formatClockDisplay(String clock) => clock.replaceFirst(':', '.');

/// Tentukan status operasional sebuah lokasi pada waktu [now] (FR-A16).
///
/// Asumsi: rentang operasional tidak melewati tengah malam (jam tutup selalu
/// setelah jam buka — divalidasi saat penyimpanan). Jam yang tidak valid
/// dianggap **tutup** agar status "buka" tidak pernah ditampilkan keliru.
LocationOpenState computeLocationOpenState({
  required bool isEnabled,
  required String openClock,
  required String closeClock,
  required DateTime now,
}) {
  if (!isEnabled) return LocationOpenState.disabled;

  final open = parseClockToMinutes(openClock);
  final close = parseClockToMinutes(closeClock);
  if (open == null || close == null || open >= close) {
    return LocationOpenState.closedForToday;
  }

  final current = now.hour * 60 + now.minute;
  if (current < open) return LocationOpenState.beforeOpening;
  if (current < close) return LocationOpenState.open;
  return LocationOpenState.closedForToday;
}

extension LocationOpenStateLabel on LocationOpenState {
  /// Label singkat untuk chip status di UI admin.
  String get label => switch (this) {
    LocationOpenState.disabled => 'Nonaktif',
    LocationOpenState.beforeOpening => 'Belum buka',
    LocationOpenState.open => 'Buka sekarang',
    LocationOpenState.closedForToday => 'Sudah tutup',
  };
}

/// Validasi jam operasional saat admin menyimpan (FR-A16).
/// Mengembalikan pesan error, atau `null` bila valid.
String? validateOperatingHours(String openClock, String closeClock) {
  final open = parseClockToMinutes(openClock);
  if (open == null) return 'Jam buka tidak valid (format HH:mm).';
  final close = parseClockToMinutes(closeClock);
  if (close == null) return 'Jam tutup tidak valid (format HH:mm).';
  if (close <= open) return 'Jam tutup harus lebih akhir daripada jam buka.';
  return null;
}

/// Bersihkan input nomor WA dan ubah format lokal Indonesia ke `628...`.
String normalizeWhatsappNumber(String raw) {
  var cleaned = raw.replaceAll(RegExp(r'[\s\-().]'), '');
  if (cleaned.startsWith('+')) cleaned = cleaned.substring(1);
  if (cleaned.startsWith('08')) {
    cleaned = '62${cleaned.substring(1)}';
  } else if (cleaned.startsWith('8')) {
    cleaned = '62$cleaned';
  }
  return cleaned;
}

String? validateDriverName(String raw) {
  final name = raw.trim();
  if (name.isEmpty) return 'Nama ojek wajib diisi.';
  if (name.length > 100) return 'Nama ojek maksimal 100 karakter.';
  return null;
}

/// Validasi nomor WA ojek sesuai format PRD `628...` (FR-A17).
/// Mengembalikan pesan error, atau `null` bila valid.
String? validateWhatsappNumber(String raw) {
  final cleaned = normalizeWhatsappNumber(raw);
  if (cleaned.isEmpty) return 'Nomor WhatsApp wajib diisi.';
  if (!RegExp(r'^\d+$').hasMatch(cleaned)) {
    return 'Nomor WhatsApp hanya boleh berisi angka.';
  }
  if (!cleaned.startsWith('628')) {
    return 'Gunakan format 628..., contoh 6281234567890.';
  }
  if (cleaned.length < 11 || cleaned.length > 15) {
    return 'Panjang nomor harus 11–15 digit (awalan 628).';
  }
  return null;
}

String? validateVehiclePlate(String raw) {
  final plate = raw.trim();
  if (plate.isEmpty) return 'Nomor kendaraan wajib diisi.';
  if (plate.length > 30) return 'Nomor kendaraan maksimal 30 karakter.';
  if (!RegExp(r'^(?=.*\d)[A-Za-z0-9][A-Za-z0-9 -]*$').hasMatch(plate)) {
    return 'Nomor kendaraan hanya boleh berisi huruf, angka, spasi, atau tanda hubung.';
  }
  return null;
}

/// Validasi form tarif ongkir (FR-A17): nama zona wajib unik dan biaya
/// tidak negatif. [otherZoneNames] berisi nama zona lain untuk deteksi
/// duplikat (case-insensitive). Mengembalikan pesan error atau `null`.
String? validateShippingZone({
  required String zoneName,
  required String feeText,
  required Iterable<String> otherZoneNames,
}) {
  final name = zoneName.trim();
  if (name.isEmpty) return 'Nama zona wajib diisi.';
  final duplicate = otherZoneNames.any(
    (other) => other.trim().toLowerCase() == name.toLowerCase(),
  );
  if (duplicate) return 'Zona "$name" sudah ada.';
  final fee = double.tryParse(feeText.trim());
  if (fee == null) {
    return 'Biaya ongkir tidak valid (angka saja, contoh 5000).';
  }
  if (fee < 0) return 'Biaya ongkir tidak boleh negatif.';
  return null;
}

/// Ketersediaan ojek langganan untuk penugasan pengantaran (FR-A17).
enum OjekAvailability {
  /// Saklar Online dimatikan — tidak menerima penugasan.
  offline,

  /// Online dan tidak sedang mengantar — siap menerima penugasan.
  ready,

  /// Online tetapi sedang mengantar pesanan.
  busy,
}

/// Hitung ketersediaan ojek dari saklar Online/Offline dan status sibuk.
OjekAvailability computeOjekAvailability({
  required bool isOnline,
  required bool isBusy,
}) {
  if (!isOnline) return OjekAvailability.offline;
  return isBusy ? OjekAvailability.busy : OjekAvailability.ready;
}

extension OjekAvailabilityLabel on OjekAvailability {
  /// Label singkat untuk chip status ojek di UI admin.
  String get label => switch (this) {
    OjekAvailability.offline => 'Offline',
    OjekAvailability.ready => 'Siap antar',
    OjekAvailability.busy => 'Sibuk',
  };
}

/// Format rupiah ringkas tanpa dependensi locale: `5000` → `Rp 5.000`.
String formatRupiah(num value) {
  final negative = value.isNegative;
  final digits = value.abs().round().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return '${negative ? '-' : ''}Rp $buffer';
}
