import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/core/logic/driver_assignment_logic.dart';

void main() {
  test('WhatsApp URI normalizes Indonesian number and encodes message', () {
    final uri = buildDriverWhatsappUri(
      whatsappNumber: '081234567890',
      message: 'Pesanan #TKT-101 & alamat Jalan A',
    );

    expect(uri.scheme, 'https');
    expect(uri.host, 'wa.me');
    expect(uri.path, '/6281234567890');
    expect(uri.queryParameters['text'], 'Pesanan #TKT-101 & alamat Jalan A');
  });

  test('WhatsApp URI rejects invalid number', () {
    expect(
      () => buildDriverWhatsappUri(whatsappNumber: '08123', message: 'Pesanan'),
      throwsArgumentError,
    );
  });

  test('Google Maps URI only uses provided coordinates', () {
    final uri = buildGoogleMapsUri(latitude: -6.2241, longitude: 106.8095);

    expect(uri.toString(), 'https://www.google.com/maps?q=-6.2241%2C106.8095');
  });

  test('assignment message includes available order data', () {
    final message = buildDriverAssignmentMessage(
      ticketCode: '#TKT-101',
      customerName: 'Pelanggan Supabase',
      customerWhatsapp: '6281234567890',
      address: 'Jl. Contoh No. 12',
      items: const [
        DriverAssignmentItem(
          name: 'Pentol Kuah',
          quantity: 2,
          toppings: ['Extra pentol'],
          note: 'Sambal dipisah',
        ),
      ],
      totalPayment: 61700,
      googleMapsUri: buildGoogleMapsUri(latitude: -6.2241, longitude: 106.8095),
    );

    expect(message, contains('Kode tiket: #TKT-101'));
    expect(message, contains('Nama pelanggan: Pelanggan Supabase'));
    expect(message, contains('WhatsApp pelanggan: 6281234567890'));
    expect(message, contains('Alamat pengantaran: Jl. Contoh No. 12'));
    expect(message, contains('2x Pentol Kuah'));
    expect(message, contains('Topping: Extra pentol'));
    expect(message, contains('Catatan: Sambal dipisah'));
    expect(message, contains('Total pesanan: Rp 61.700'));
    expect(message, contains('https://www.google.com/maps'));
    expect(message, contains('Silakan kirim secara manual'));
  });

  test('assignment message omits unavailable customer and address data', () {
    final message = buildDriverAssignmentMessage(
      ticketCode: '#TKT-102',
      customerName: 'Pelanggan',
      items: const [],
      totalPayment: 10000,
    );

    expect(message, isNot(contains('WhatsApp pelanggan')));
    expect(message, isNot(contains('Alamat pengantaran')));
    expect(message, isNot(contains('Lokasi Google Maps')));
  });

  test('customer WhatsApp message is prefilled with order details', () {
    final message = buildCustomerOrderMessage(
      ticketCode: '#TKT-103',
      customerName: 'Pelanggan',
      status: 'Diproses',
      address: 'Jl. Contoh No. 12',
      items: const [DriverAssignmentItem(name: 'Pentol Kuah', quantity: 2)],
    );

    expect(message, contains('#TKT-103'));
    expect(message, contains('Pelanggan'));
    expect(message, contains('Jl. Contoh No. 12'));
    expect(message, contains('2x Pentol Kuah'));
    expect(message, contains('secara manual'));
  });
}
