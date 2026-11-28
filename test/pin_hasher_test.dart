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
          'c2FsdDEyMzQ=:6586e8be6c37371e80b859a28246be8531b68443e0ec41748e8114dc0cf84289';
      expect(PinHasher.needsUpgrade(legacyHash), isTrue);
      expect(PinHasher.verifyPin('1234', legacyHash), isTrue);
      expect(PinHasher.verifyPin('9999', legacyHash), isFalse);
    });
  });
}
