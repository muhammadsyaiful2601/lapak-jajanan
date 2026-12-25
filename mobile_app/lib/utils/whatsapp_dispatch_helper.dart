import 'package:url_launcher/url_launcher.dart';

/// Helper terpusat untuk mengirim detail pesanan ke kurir (ojek) lewat
/// WhatsApp dan membuka Google Maps sharelock lokasi pelanggan.
///
/// Digunakan oleh halaman kasir saat memulai pengiriman (`Diantar`) dan saat
/// ingin membuka ulang chat kurir.
class WhatsappDispatchHelper {
  WhatsappDispatchHelper._();

  /// Normalisasi nomor WhatsApp Indonesia menjadi format internasional
  /// `628...` tanpa karakter non-angka.
  ///
  /// Mendukung `08...`, `+628...`, `8...`, dan `628...`.
  static String normalizeIndonesianWhatsApp(String raw) {
    var digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('62')) {
      // Sudah internasional; pastikan tidak ada ganda "62".
      return digits.length > 12 ? digits.substring(0, 12) : digits;
    }
    if (digits.startsWith('0')) {
      return '62${digits.substring(1)}';
    }
    // Awalan tanpa 0 atau 62 (mis. "812...").
    return '62$digits';
  }

  /// Membangun link Google Maps sharelock dari koordinat, dengan fallback ke
  /// pencarian teks alamat bila koordinat kosong.
  static String buildMapsLink({
    required double? latitude,
    required double? longitude,
    required String? addressText,
  }) {
    final hasCoords =
        latitude != null &&
        longitude != null &&
        latitude.isFinite &&
        longitude.isFinite;

    if (hasCoords) {
      return 'https://www.google.com/maps/search/?api=1&query=${latitude.toStringAsFixed(6)},${longitude.toStringAsFixed(6)}';
    }
    final query = (addressText ?? '').trim();
    final encoded = Uri.encodeComponent(query);
    return 'https://www.google.com/maps/search/?api=1&query=$encoded';
  }

  /// Menyusun teks pesan ringkas dalam bahasa Indonesia untuk kurir.
  static String buildDriverMessage({
    required String orderNumber,
    required String customerName,
    required String customerWhatsApp,
    required String? address,
    required List<String> itemLines,
    required String paymentLabel,
    required String amountLabel,
    required String mapsLink,
  }) {
    final buffer = StringBuffer();
    buffer.writeln('Yth. Kurir, ada pesanan baru untuk diantar.');
    buffer.writeln();
    buffer.writeln('ID Pesanan: $orderNumber');
    buffer.writeln('Nama Pelanggan: $customerName');
    if (customerWhatsApp.isNotEmpty) {
      buffer.writeln('No. HP Pelanggan: $customerWhatsApp');
    }
    buffer.writeln('Alamat: ${address?.isNotEmpty == true ? address : 'Tidak ada alamat'}');
    buffer.writeln();
    buffer.writeln('Ringkasan Pesanan:');
    for (final line in itemLines) {
      buffer.writeln('- $line');
    }
    buffer.writeln();
    buffer.writeln('Pembayaran: $paymentLabel');
    buffer.writeln('Tagihan: $amountLabel');
    buffer.writeln();
    buffer.writeln('Titik pengantaran (Google Maps):');
    buffer.writeln(mapsLink);
    buffer.writeln();
    buffer.writeln('Mohon konfirmasi penerimaan sebelum berangkat. Terima kasih!');
    return buffer.toString();
  }

  /// Membuka WhatsApp ke nomor dengan pesan teks terisi.
  ///
  /// Mengembalikan `true` bila permintaan dibuka, `false` bila tidak ada
  /// aplikasi WhatsApp atau terjadi kegagalan. Panggilan di luar `await`
  /// tidak membatalkan perubahan status pesanan di sisi aplikasi.
  static Future<bool> openDriverChat({
    required String driverWhatsAppNumber,
    required String message,
  }) async {
    final phone = normalizeIndonesianWhatsApp(driverWhatsAppNumber);
    final uri = Uri.https('wa.me', '/$phone', {'text': message});
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}