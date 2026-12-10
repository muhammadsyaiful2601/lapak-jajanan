import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/core/utils/ticket_code_generator.dart';

void main() {
  group('TicketCodeGenerator', () {
    test('mulai dari TKT-101 saat belum ada data', () {
      expect(TicketCodeGenerator.nextFrom(const []), 'TKT-101');
    });

    test('melanjutkan nomor tertinggi yang sudah ada', () {
      expect(
        TicketCodeGenerator.nextFrom(['TKT-101', 'TKT-104', 'TKT-103']),
        'TKT-105',
      );
    });

    test('mengabaikan kode yang tidak sesuai pola', () {
      expect(
        TicketCodeGenerator.nextFrom(['#KD-5082', 'TKT-101', 'POS-9', null]),
        'TKT-102',
      );
    });

    test('mendukung nomor lebih dari 999', () {
      expect(TicketCodeGenerator.nextFrom(['TKT-999']), 'TKT-1000');
    });

    test('format dan parse saling konsisten', () {
      expect(TicketCodeGenerator.format(101), 'TKT-101');
      expect(TicketCodeGenerator.parseSequence('TKT-101'), 101);
      expect(TicketCodeGenerator.parseSequence('tkt-042'), 42);
      expect(TicketCodeGenerator.parseSequence('KD-101'), isNull);
    });
  });
}
