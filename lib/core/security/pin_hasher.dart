import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Offline salted PIN hashing using iterated HMAC-SHA256 (PBKDF2-like).
/// Plaintext PINs are never persisted.
class PinHasher {
  static const int _iterations = 10000;
  static const int _saltBytes = 16;

  static String generateSalt() {
    final random = Random.secure();
    final bytes = List<int>.generate(_saltBytes, (_) => random.nextInt(256));
    return base64UrlEncode(bytes);
  }

  static String hashPin(String pin, String salt) {
    final saltBytes = utf8.encode(salt);
    final pinBytes = utf8.encode(pin);
    final hmac = Hmac(sha256, pinBytes);

    // Initial block derived from salt + counter 1.
    var u = hmac.convert([...saltBytes, 0, 0, 0, 1]).bytes;
    final dk = List<int>.from(u);

    for (var i = 1; i < _iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < dk.length; j++) {
        dk[j] ^= u[j];
      }
    }
    return base64UrlEncode(dk);
  }

  static bool verifyPin(String pin, String salt, String expectedHash) {
    final actualHash = hashPin(pin, salt);
    return _constantTimeEquals(actualHash, expectedHash);
  }

  static bool _constantTimeEquals(String a, String b) {
    final aBytes = utf8.encode(a);
    final bBytes = utf8.encode(b);
    if (aBytes.length != bBytes.length) return false;
    var diff = 0;
    for (var i = 0; i < aBytes.length; i++) {
      diff |= aBytes[i] ^ bBytes[i];
    }
    return diff == 0;
  }
}
