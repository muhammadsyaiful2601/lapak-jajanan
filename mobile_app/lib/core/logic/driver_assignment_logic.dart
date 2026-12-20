import 'package:lapak_jajanan/core/logic/operational_logic.dart';

class DriverAssignmentItem {
  const DriverAssignmentItem({
    required this.name,
    required this.quantity,
    this.toppings = const [],
    this.note,
  });

  final String name;
  final int quantity;
  final List<String> toppings;
  final String? note;
}

Uri buildDriverWhatsappUri({
  required String whatsappNumber,
  required String message,
}) {
  final normalized = normalizeWhatsappNumber(whatsappNumber);
  if (validateWhatsappNumber(normalized) != null) {
    throw ArgumentError.value(
      whatsappNumber,
      'whatsappNumber',
      'Nomor WhatsApp ojek tidak valid.',
    );
  }
  return Uri.https('wa.me', '/$normalized', {'text': message});
}

Uri buildGoogleMapsUri({required double latitude, required double longitude}) {
  if (!latitude.isFinite ||
      !longitude.isFinite ||
      latitude < -90 ||
      latitude > 90 ||
      longitude < -180 ||
      longitude > 180) {
    throw ArgumentError('Koordinat Google Maps tidak valid.');
  }
  return Uri.https('www.google.com', '/maps', {'q': '$latitude,$longitude'});
}

String buildDriverAssignmentMessage({
  required String ticketCode,
  required String customerName,
  String? customerWhatsapp,
  String? address,
  required List<DriverAssignmentItem> items,
  required int totalPayment,
  Uri? googleMapsUri,
}) {
  final lines = <String>[
    'Penugasan Pesanan DELIVERY',
    'Kode tiket: $ticketCode',
    'Nama pelanggan: $customerName',
  ];
  final whatsapp = customerWhatsapp?.trim();
  if (whatsapp != null && whatsapp.isNotEmpty) {
    lines.add('WhatsApp pelanggan: $whatsapp');
  }
  final deliveryAddress = address?.trim();
  if (deliveryAddress != null && deliveryAddress.isNotEmpty) {
    lines.add('Alamat pengantaran: $deliveryAddress');
  }
  if (googleMapsUri != null) {
    lines.add('Lokasi Google Maps: ${googleMapsUri.toString()}');
  }
  lines.add('Rincian pesanan:');
  for (final item in items) {
    lines.add('- ${item.quantity}x ${item.name}');
    if (item.toppings.isNotEmpty) {
      lines.add('  Topping: ${item.toppings.join(', ')}');
    }
    final note = item.note?.trim();
    if (note != null && note.isNotEmpty) {
      lines.add('  Catatan: $note');
    }
  }
  lines.add('Total pesanan: ${formatRupiah(totalPayment)}');
  lines.add('');
  lines.add('Pesan ini dibuat oleh admin. Silakan kirim secara manual.');
  return lines.join('\n');
}

String buildCustomerOrderMessage({
  required String ticketCode,
  required String customerName,
  required String status,
  String? address,
  required List<DriverAssignmentItem> items,
}) {
  final lines = <String>[
    'Halo $customerName, kami menghubungi Anda terkait pesanan $ticketCode.',
    'Status pesanan: $status',
  ];
  final deliveryAddress = address?.trim();
  if (deliveryAddress != null && deliveryAddress.isNotEmpty) {
    lines.add('Alamat pengantaran: $deliveryAddress');
  }
  lines.add('Rincian pesanan:');
  for (final item in items) {
    lines.add('- ${item.quantity}x ${item.name}');
    if (item.toppings.isNotEmpty) {
      lines.add('  Topping: ${item.toppings.join(', ')}');
    }
    final note = item.note?.trim();
    if (note != null && note.isNotEmpty) {
      lines.add('  Catatan: $note');
    }
  }
  lines.add('');
  lines.add('Pesan disiapkan admin; pengiriman tetap dilakukan secara manual.');
  return lines.join('\n');
}
