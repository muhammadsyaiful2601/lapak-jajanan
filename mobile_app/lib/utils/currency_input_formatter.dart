import 'package:flutter/services.dart';

final RegExp _nonDigitPattern = RegExp(r'\D');

/// Formatter input Rupiah dengan pemisah ribuan titik (`.`) gaya Indonesia.
///
/// Hanya menerima digit angka (`0-9`) dan memformat ulang teks secara
/// real-time, misalnya `1000` menjadi `1.000` dan `15000` menjadi `15.000`.
class CurrencyInputFormatter extends TextInputFormatter {
  const CurrencyInputFormatter();

  static const int _dotRune = 0x2E;

  /// Memformat [rawText] menjadi teks Rupiah dengan pemisah ribuan.
  static String formatRupiahInput(String rawText) {
    final digits = rawText.replaceAll(_nonDigitPattern, '');
    if (digits.isEmpty) return '';

    final buffer = StringBuffer();
    for (var index = 0; index < digits.length; index++) {
      if (index > 0 && (digits.length - index) % 3 == 0) buffer.write('.');
      buffer.write(digits[index]);
    }
    return buffer.toString();
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final formatted = formatRupiahInput(newValue.text);
    if (formatted == newValue.text) return newValue;

    final caret = newValue.selection.baseOffset.clamp(0, newValue.text.length);
    final digitsBeforeCaret = newValue.text
        .substring(0, caret)
        .replaceAll(_nonDigitPattern, '')
        .length;

    var newCaret = 0;
    var digitCount = 0;
    for (final rune in formatted.runes) {
      newCaret++;
      if (rune == _dotRune) continue;
      digitCount++;
      if (digitCount == digitsBeforeCaret) break;
    }

    return newValue.copyWith(
      text: formatted,
      selection: TextSelection.collapsed(offset: newCaret),
      composing: TextRange.empty,
    );
  }
}

/// Mengubah teks Rupiah (misalnya `1.000` atau `15000`) menjadi [int].
int parseRupiahInt(String text) {
  final digits = text.replaceAll(_nonDigitPattern, '');
  return int.tryParse(digits) ?? 0;
}
