import 'package:flutter_test/flutter_test.dart';
import 'package:zapi/core/utils/validators.dart';

void main() {
  group('Validators', () {
    test('normalizes usernames cleanly', () {
      expect(Validators.normalizeUsername('  @Maria_Zapi '), equals('maria_zapi'));
      expect(Validators.normalizeUsername('joao.silva'), equals('joao.silva'));
    });

    test('validates usernames with strict rules', () {
      expect(Validators.validateUsername('@marina_2025'), isNull);
      expect(Validators.validateUsername('ab'), isNotNull);
      expect(Validators.validateUsername('.marina'), isNotNull);
      expect(Validators.validateUsername('marina.'), isNotNull);
      expect(Validators.validateUsername('marina@dev'), isNotNull);
    });

    test('validates display name and about limits', () {
      expect(Validators.validateDisplayName('Z'), isNotNull);
      expect(Validators.validateDisplayName('Zapi User'), isNull);
      expect(Validators.validateAbout('x' * 141), isNotNull);
      expect(Validators.validateAbout('Disponível'), isNull);
    });

    test('validates email, password, and contact lookup', () {
      expect(Validators.validateEmail('dev@zapi.app'), isNull);
      expect(Validators.validateEmail('invalid-email'), isNotNull);
      expect(Validators.validatePassword('12345'), isNotNull);
      expect(Validators.validatePassword('123456'), isNull);
      expect(Validators.validateContactLookup('ZP-4K8M9P2X'), isNull);
      expect(Validators.validateContactLookup('@marina'), isNull);
      expect(Validators.validateContactLookup('ZP-INVALID1'), isNotNull);
    });
  });
}
