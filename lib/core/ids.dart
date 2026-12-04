import 'dart:math';

final Random _random = Random.secure();

/// Random hex string with [bytes] bytes of entropy (default 16 = 128 bits).
/// Used for record ids (safe to sync later) and for the database key.
String randomHex([int bytes = 16]) {
  final buffer = StringBuffer();
  for (var i = 0; i < bytes; i++) {
    buffer.write(_random.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return buffer.toString();
}
