import 'package:flutter_test/flutter_test.dart';
import 'package:kiosk_khata/core/security/pin_hasher.dart';

void main() {
  group('PinHasher', () {
    test('hashes deterministically for same PIN and salt', () {
      final salt = PinHasher.generateSalt();
      final hash1 = PinHasher.hashPin('1234', salt);
      final hash2 = PinHasher.hashPin('1234', salt);

      expect(hash1, equals(hash2));
      expect(hash1, isNot(equals('1234')));
    });

    test('produces different hashes for different salts', () {
      final s1 = PinHasher.generateSalt();
      final s2 = PinHasher.generateSalt();

      expect(s1, isNot(equals(s2)));
      expect(PinHasher.hashPin('4321', s1), isNot(equals(PinHasher.hashPin('4321', s2))));
    });

    test('verifies matching PIN and rejects wrong PIN', () {
      final salt = PinHasher.generateSalt();
      final hash = PinHasher.hashPin('987654', salt);

      expect(PinHasher.verifyPin('987654', salt, hash), isTrue);
      expect(PinHasher.verifyPin('987655', salt, hash), isFalse);
    });
  });
}
