import 'package:flutter_test/flutter_test.dart';
import 'package:zapi/core/utils/public_id_helper.dart';

void main() {
  group('PublicIdHelper', () {
    test('generates valid public IDs using unambiguous alphabet', () {
      for (var i = 0; i < 20; i++) {
        final id = PublicIdHelper.generate();
        expect(PublicIdHelper.isValid(id), isTrue);
        expect(id.contains(RegExp(r'[01ILO]')), isFalse);
      }
    });

    test('normalizes missing hyphen and lowercase input', () {
      expect(PublicIdHelper.normalize(' zp4k8m9p2x '), equals('ZP-4K8M9P2X'));
      expect(PublicIdHelper.isValid('zp-4k8m9p2x'), isTrue);
    });

    test('extracts public IDs and usernames from zapi links, QR values, and text', () {
      expect(
        PublicIdHelper.extractSearchIdentifier('zapi://add?id=zp-4k8m9p2x'),
        equals('ZP-4K8M9P2X'),
      );
      expect(
        PublicIdHelper.extractSearchIdentifier('zapi:ZP-4K8M9P2X'),
        equals('ZP-4K8M9P2X'),
      );
      expect(
        PublicIdHelper.extractSearchIdentifier(
          'Me adicione no Zapi usando ZP4K8M9P2X agora!',
        ),
        equals('ZP-4K8M9P2X'),
      );
      expect(
        PublicIdHelper.extractSearchIdentifier('zapi://contact/@Marina_Dev'),
        equals('@marina_dev'),
      );
    });
  });
}
