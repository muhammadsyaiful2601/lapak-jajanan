import 'package:supabase_flutter/supabase_flutter.dart';

/// Generator kode tiket pesanan dengan format `TKT-101`, `TKT-102`, dst.
///
/// Urutan dimulai dari [firstSequence] (101) agar selaras dengan contoh pada
/// PRD. Angka tidak di-reset setiap hari sehingga kode selalu unik selama
/// data pesanan masih tersimpan di tabel `orders`.
///
/// Pemakaian:
/// ```dart
/// final code = TicketCodeGenerator.nextFrom(['TKT-101', 'TKT-104']);
/// // TKT-105
/// ```
class TicketCodeGenerator {
  const TicketCodeGenerator._();

  static const String prefix = 'TKT';
  static const int firstSequence = 101;

  static final RegExp _pattern = RegExp(r'^TKT-(\d+)$', caseSensitive: false);

  /// Format angka urutan menjadi kode tiket, mis. `101` → `TKT-101`.
  static String format(int sequence) => '$prefix-$sequence';

  /// Ambil angka urutan dari kode tiket. Mengembalikan `null` bila tidak valid.
  static int? parseSequence(String? code) {
    if (code == null) return null;
    final match = _pattern.firstMatch(code.trim());
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  /// Hitung kode berikutnya dari kumpulan kode yang sudah ada.
  ///
  /// Kode yang tidak sesuai pola `TKT-<angka>` diabaikan. Bila belum ada data,
  /// hasilnya [firstSequence] (`TKT-101`).
  static String nextFrom(Iterable<String?> existingCodes) {
    var highest = firstSequence - 1;
    for (final code in existingCodes) {
      final sequence = parseSequence(code);
      if (sequence != null && sequence > highest) {
        highest = sequence;
      }
    }
    return format(highest + 1);
  }

  /// Buat kode tiket berikutnya langsung dari database.
  ///
  /// Prioritas memakai fungsi RPC `next_ticket_code()` (lihat
  /// `database/rpc_ticket_code.sql`) karena atomik dan aman dari race
  /// condition. Bila fungsi belum dipasang, fallback membaca `orders` lalu
  /// menghitung urutan tertinggi di sisi klien.
  static Future<String> generate(SupabaseClient client) async {
    try {
      final result = await client.rpc('next_ticket_code');
      if (result is String && parseSequence(result) != null) {
        return result;
      }
    } catch (_) {
      // Fungsi RPC belum tersedia — lanjut ke fallback query.
    }

    final rows = await client
        .from('orders')
        .select('ticket_code')
        .like('ticket_code', '$prefix-%')
        .order('created_at', ascending: false)
        .limit(500);

    final codes = (rows as List)
        .whereType<Map>()
        .map((row) => row['ticket_code']?.toString());

    return nextFrom(codes);
  }

  /// Sama seperti [generate], tetapi mencoba beberapa kali bila terjadi
  /// bentrok kode (mis. dua perangkat membuat pesanan bersamaan).
  static Future<String> generateWithRetry(
    SupabaseClient client, {
    int maxAttempts = 3,
  }) async {
    Object? lastError;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        return await generate(client);
      } catch (error) {
        lastError = error;
      }
    }
    throw StateError(
      'Gagal membuat kode tiket setelah $maxAttempts percobaan: $lastError',
    );
  }
}
