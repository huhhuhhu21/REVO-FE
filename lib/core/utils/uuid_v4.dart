import 'dart:math';

class UuidV4 {
  UuidV4._();

  static final Random _random = Random.secure();

  static String generate() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));

    // Phiên bản 4 (bits 12..15 của time_hi_and_version = 0100)
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    // Biến thể RFC 4122 (bits 6..7 của clock_seq_hi_and_reserved = 10)
    bytes[8] = (bytes[8] & 0x3f) | 0x80;

    String hex(int byte) => byte.toRadixString(16).padLeft(2, '0');

    final buffer = StringBuffer();
    for (int i = 0; i < 16; i++) {
      buffer.write(hex(bytes[i]));
      if (i == 3 || i == 5 || i == 7 || i == 9) {
        buffer.write('-');
      }
    }
    return buffer.toString();
  }
}
