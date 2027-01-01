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

/// Bersihkan input nomor WA: buang spasi/tanda hubung dan prefix `+`.
String normalizeWhatsappNumber(String raw) {
  var cleaned = raw.replaceAll(RegExp(r'[\s\-().]'), '');
  if (cleaned.startsWith('+')) cleaned = cleaned.substring(1);
  return cleaned;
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

/// Normalisasi nomor WhatsApp gerai: izinkan awalan lokal `08...` → `628...`.
String normalizeStoreWhatsApp(String raw) {
  final cleaned = normalizeWhatsappNumber(raw);
  if (cleaned.startsWith('0') && cleaned.length >= 10 && cleaned.length <= 13) {
    return '62${cleaned.substring(1)}';
  }
  return cleaned;
}

/// Validasi nomor WhatsApp gerai (menerima awalan 08... yang dikonversi ke 628...).
String? validateStoreWhatsApp(String raw) =>
    validateWhatsappNumber(normalizeStoreWhatsApp(raw));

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

/// Batas maksimum nilai angka yang dapat disimpan ke kolom INTEGER/int4
/// database. Nilai di atas batas ini ditolak di client-side sebelum dikirim
/// ke Supabase untuk menghindari error `22003 numeric value out of range`.
const kMaxNumericInputValue = 2000000000;

/// Validasi batas maksimum nilai angka (harga, ongkir, stok, dll.).
/// Mengembalikan pesan error bila melebihi batas, atau `null` bila valid.
String? validateNumericLimit(num value) {
  if (value > kMaxNumericInputValue) {
    return 'Nilai melebihi batas maksimum yang diizinkan '
        '(maks. Rp2.000.000.000).';
  }
  if (value.isNegative) {
    return 'Nilai tidak boleh negatif.';
  }
  return null;
}

/// Gabungkan penyebab spesifik dengan info rollback untuk umpan balik
/// saat penyimpanan gagal dan state/UI dikembalikan ke nilai sebelumnya.
String rollbackErrorMessage(String cause) =>
    'Gagal menyimpan: $cause Perubahan dibatalkan dan data dikembalikan '
    'seperti semula.';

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
