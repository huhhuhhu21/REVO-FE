import 'dart:convert';

/// Trình sinh chuỗi VietQR chuẩn EMVCo / NAPAS 247 (chuyển khoản nhanh 24/7 đến số tài khoản)
/// hoàn toàn offline (không gọi API bên thứ 3), tương thích với các ứng dụng ngân hàng Việt Nam.
abstract final class VietQrBuilder {
  static const String _napasGuid = 'A000000727';
  static const String _serviceCodeAccount = 'QRIBFTTA';
  static const String _currencyVnd = '704';
  static const String _countryVn = 'VN';

  static const Map<String, String> _vietnameseMap = {
    'à': 'a', 'á': 'a', 'ạ': 'a', 'ả': 'a', 'ã': 'a',
    'â': 'a', 'ầ': 'a', 'ấ': 'a', 'ậ': 'a', 'ẩ': 'a', 'ẫ': 'a',
    'ă': 'a', 'ằ': 'a', 'ắ': 'a', 'ặ': 'a', 'ẳ': 'a', 'ẵ': 'a',
    'è': 'e', 'é': 'e', 'ẹ': 'e', 'ẻ': 'e', 'ẽ': 'e',
    'ê': 'e', 'ề': 'e', 'ế': 'e', 'ệ': 'e', 'ể': 'e', 'ễ': 'e',
    'ì': 'i', 'í': 'i', 'ị': 'i', 'ỉ': 'i', 'ĩ': 'i',
    'ò': 'o', 'ó': 'o', 'ọ': 'o', 'ỏ': 'o', 'õ': 'o',
    'ô': 'o', 'ồ': 'o', 'ố': 'o', 'ộ': 'o', 'ổ': 'o', 'ỗ': 'o',
    'ơ': 'o', 'ờ': 'o', 'ớ': 'o', 'ợ': 'o', 'ở': 'o', 'ỡ': 'o',
    'ù': 'u', 'ú': 'u', 'ụ': 'u', 'ủ': 'u', 'ũ': 'u',
    'ư': 'u', 'ừ': 'u', 'ứ': 'u', 'ự': 'u', 'ử': 'u', 'ữ': 'u',
    'ỳ': 'y', 'ý': 'y', 'ỵ': 'y', 'ỷ': 'y', 'ỹ': 'y',
    'đ': 'd',
    'À': 'A', 'Á': 'A', 'Ạ': 'A', 'Ả': 'A', 'Ã': 'A',
    'Â': 'A', 'Ầ': 'A', 'Ấ': 'A', 'Ậ': 'A', 'Ẩ': 'A', 'Ẫ': 'A',
    'Ă': 'A', 'Ằ': 'A', 'Ắ': 'A', 'Ặ': 'A', 'Ẳ': 'A', 'Ẵ': 'A',
    'È': 'E', 'É': 'E', 'Ẹ': 'E', 'Ẻ': 'E', 'Ẽ': 'E',
    'Ê': 'E', 'Ề': 'E', 'Ế': 'E', 'Ệ': 'E', 'Ể': 'E', 'Ễ': 'E',
    'Ì': 'I', 'Í': 'I', 'Ị': 'I', 'Ỉ': 'I', 'Ĩ': 'I',
    'Ò': 'O', 'Ó': 'O', 'Ọ': 'O', 'Ỏ': 'O', 'Õ': 'O',
    'Ô': 'O', 'Ồ': 'O', 'Ố': 'O', 'Ộ': 'O', 'Ổ': 'O', 'Ỗ': 'O',
    'Ơ': 'O', 'Ờ': 'O', 'Ớ': 'O', 'Ợ': 'O', 'Ở': 'O', 'Ỡ': 'O',
    'Ù': 'U', 'Ú': 'U', 'Ụ': 'U', 'Ủ': 'U', 'Ũ': 'U',
    'Ư': 'U', 'Ừ': 'U', 'Ứ': 'U', 'Ự': 'U', 'Ử': 'U', 'Ữ': 'U',
    'Ỳ': 'Y', 'Ý': 'Y', 'Ỵ': 'Y', 'Ỷ': 'Y', 'Ỹ': 'Y',
    'Đ': 'D',
  };

  /// Chuyển chuỗi tiếng Việt có dấu sang không dấu (dùng cho nội dung chuyển khoản & tìm kiếm).
  static String stripVietnameseDiacritics(String input) {
    final buffer = StringBuffer();
    for (int i = 0; i < input.length; i++) {
      final ch = input[i];
      buffer.write(_vietnameseMap[ch] ?? ch);
    }
    return buffer.toString();
  }

  /// Làm sạch nội dung chuyển khoản theo chuẩn NAPAS ASCII (chữ hoa, số, khoảng trắng).
  static String sanitizeMemo(String raw, {int maxLength = 50}) {
    final ascii = stripVietnameseDiacritics(raw)
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z0-9\s\-_]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (ascii.length <= maxLength) return ascii;
    return ascii.substring(0, maxLength).trimRight();
  }

  /// Chuẩn hóa tên chủ tài khoản ngân hàng (in hoa, không dấu).
  static String normalizeAccountHolder(String raw) {
    return stripVietnameseDiacritics(raw)
        .toUpperCase()
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _tlv(String id, String value) {
    final len = value.length.toString().padLeft(2, '0');
    return '$id$len$value';
  }

  /// Tính mã kiểm tra CRC16-CCITT (FALSE: poly 0x1021, init 0xFFFF, không đảo bit).
  static String crc16Ccitt(String input) {
    final bytes = utf8.encode(input);
    int crc = 0xFFFF;
    for (final byte in bytes) {
      crc ^= (byte & 0xFF) << 8;
      for (int bit = 0; bit < 8; bit++) {
        if ((crc & 0x8000) != 0) {
          crc = ((crc << 1) ^ 0x1021) & 0xFFFF;
        } else {
          crc = (crc << 1) & 0xFFFF;
        }
      }
    }
    return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
  }

  /// Tạo chuỗi EMVCo VietQR đầy đủ (NAPAS 247 chuyển khoản tới số tài khoản).
  static String build({
    required String bankBin,
    required String accountNumber,
    int? amount,
    String? addInfo,
  }) {
    final cleanBin = bankBin.trim();
    final cleanAccount = accountNumber.trim().replaceAll(RegExp(r'\s+'), '');

    if (!RegExp(r'^\d{6}$').hasMatch(cleanBin)) {
      throw ArgumentError('Mã BIN ngân hàng phải gồm đúng 6 chữ số.');
    }
    if (!RegExp(r'^[0-9A-Za-z]{4,30}$').hasMatch(cleanAccount)) {
      throw ArgumentError('Số tài khoản ngân hàng không hợp lệ.');
    }

    final hasAmount = amount != null && amount > 0;
    final beneficiary =
        _tlv('00', cleanBin) + _tlv('01', cleanAccount);
    final merchantAccount =
        _tlv('00', _napasGuid) +
        _tlv('01', beneficiary) +
        _tlv('02', _serviceCodeAccount);

    final buffer = StringBuffer()
      ..write(_tlv('00', '01'))
      ..write(_tlv('01', hasAmount ? '12' : '11'))
      ..write(_tlv('38', merchantAccount))
      ..write(_tlv('53', _currencyVnd));

    if (hasAmount) {
      buffer.write(_tlv('54', amount.toString()));
    }

    buffer.write(_tlv('58', _countryVn));

    if (addInfo != null && addInfo.trim().isNotEmpty) {
      final sanitized = sanitizeMemo(addInfo);
      if (sanitized.isNotEmpty) {
        buffer.write(_tlv('62', _tlv('08', sanitized)));
      }
    }

    final withoutCrc = '${buffer.toString()}6304';
    final crc = crc16Ccitt(withoutCrc);
    return '$withoutCrc$crc';
  }
}
