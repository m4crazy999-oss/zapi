import 'package:flutter_test/flutter_test.dart';
import 'package:zapi/core/utils/pin_hasher.dart';

void main() {
  group('PinHasher', () {
    test('creates stretched v2 hash and verifies matching PIN', () {
      final hash = PinHasher.createSaltedHash('2580');
      expect(hash.startsWith('v2:'), isTrue);
      expect(PinHasher.needsUpgrade(hash), isFalse);
      expect(PinHasher.verifyPin('2580', hash), isTrue);
      expect(PinHasher.verifyPin('0000', hash), isFalse);
    });

    test('produces unique salts for identical PINs', () {
      final first = PinHasher.createSaltedHash('1357');
      final second = PinHasher.createSaltedHash('1357');
      expect(first, isNot(equals(second)));
    });

    test('keeps backward compatibility with v1 salt:sha256 hashes and flags upgrade', () {
      // SHA-256 of "c2FsdDEyMzQ=:1234"
      const legacyHash =
          'c2FsdDEyMzQ=:9fd6f564f7b19de3b5ccee9678ecabae071d9501f94672dd86fbe1bd1b18344e';
      expect(PinHasher.needsUpgrade(legacyHash), isTrue);
      expect(PinHasher.verifyPin('1234', legacyHash), isTrue);
      expect(PinHasher.verifyPin('9999', legacyHash), isFalse);
    });
  });
}
