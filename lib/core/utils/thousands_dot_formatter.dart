import 'package:flutter/services.dart';

/// Định dạng số nguyên dương có dấu chấm `.` phân cách hàng nghìn khi nhập liệu
/// (VD: `1500000` → `1.500.000`).
class ThousandsDotInputFormatter extends TextInputFormatter {
  static String formatDigits(String rawDigits) {
    final cleaned = rawDigits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (cleaned.isEmpty) return '';

    final buf = StringBuffer();
    for (var i = 0; i < cleaned.length; i++) {
      final fromRight = cleaned.length - i;
      buf.write(cleaned[i]);
      if (fromRight > 1 && fromRight % 3 == 1) {
        buf.write('.');
      }
    }
    return buf.toString();
  }

  static String formatInt(int value) => formatDigits(value.toString());

  static int? parse(String? text) {
    final digits = (text ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return null;
    return int.tryParse(digits);
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text;
    final selectionEnd = newValue.selection.end.clamp(0, raw.length);

    var digitsBeforeCursor = 0;
    for (var i = 0; i < selectionEnd; i++) {
      final code = raw.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        digitsBeforeCursor++;
      }
    }

    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length > 15) {
      digits = digits.substring(0, 15);
    }

    final formatted = formatDigits(digits);
    if (formatted.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    var cursor = 0;
    var seenDigits = 0;
    while (cursor < formatted.length && seenDigits < digitsBeforeCursor) {
      final code = formatted.codeUnitAt(cursor);
      if (code >= 48 && code <= 57) {
        seenDigits++;
      }
      cursor++;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: cursor),
    );
  }
}
