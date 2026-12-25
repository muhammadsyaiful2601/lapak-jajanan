import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lapak_jajanan/utils/currency_input_formatter.dart';

void main() {
  group('CurrencyInputFormatter.formatRupiahInput', () {
    test('memformat angka dengan pemisah ribuan titik', () {
      expect(CurrencyInputFormatter.formatRupiahInput('1000'), '1.000');
      expect(CurrencyInputFormatter.formatRupiahInput('2000'), '2.000');
      expect(CurrencyInputFormatter.formatRupiahInput('15000'), '15.000');
      expect(CurrencyInputFormatter.formatRupiahInput('1000000'), '1.000.000');
    });

    test('menyaring input non-angka', () {
      expect(CurrencyInputFormatter.formatRupiahInput('Rp 12.500'), '12.500');
      expect(CurrencyInputFormatter.formatRupiahInput('abc12def3'), '123');
      expect(CurrencyInputFormatter.formatRupiahInput(''), '');
      expect(CurrencyInputFormatter.formatRupiahInput('...'), '');
    });

    test('mempertahankan nol', () {
      expect(CurrencyInputFormatter.formatRupiahInput('0'), '0');
      expect(CurrencyInputFormatter.formatRupiahInput('00'), '00');
    });
  });

  group('parseRupiahInt', () {
    test('menghapus pemisah ribuan sebelum parsing', () {
      expect(parseRupiahInt('1.000'), 1000);
      expect(parseRupiahInt('15.000'), 15000);
      expect(parseRupiahInt('1.000.000'), 1000000);
      expect(parseRupiahInt('2000'), 2000);
    });

    test('menangani teks kosong dan bukan angka', () {
      expect(parseRupiahInt(''), 0);
      expect(parseRupiahInt('Rp 1.500'), 1500);
      expect(parseRupiahInt('abc'), 0);
    });
  });

  group('CurrencyInputFormatter.formatEditUpdate', () {
    final formatter = const CurrencyInputFormatter();

    test('memformat saat mengetik di akhir dan mempertahankan kursor', () {
      final result = formatter.formatEditUpdate(
        const TextEditingValue(text: '1.000'),
        TextEditingValue(
          text: '1.0005',
          selection: TextSelection.collapsed(offset: 6),
        ),
      );

      expect(result.text, '10.005');
      expect(result.selection.baseOffset, 6);
    });

    test('mempertahankan kursor saat mengetik di tengah', () {
      final result = formatter.formatEditUpdate(
        const TextEditingValue(text: '1.000'),
        TextEditingValue(
          text: '12.000',
          selection: TextSelection.collapsed(offset: 2),
        ),
      );

      expect(result.text, '12.000');
      expect(result.selection.baseOffset, 2);
    });

    test('mempertahankan kursor saat menghapus angka', () {
      final result = formatter.formatEditUpdate(
        const TextEditingValue(text: '1.000'),
        TextEditingValue(
          text: '1.00',
          selection: TextSelection.collapsed(offset: 4),
        ),
      );

      expect(result.text, '100');
      expect(result.selection.baseOffset, 3);
    });
  });
}
