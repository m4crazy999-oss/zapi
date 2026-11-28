import 'package:flutter_test/flutter_test.dart';
import 'package:zapi/core/utils/qr_code_encoder.dart';

void main() {
  group('QrCodeEncoder', () {
    bool isFinderPattern(QrCodeMatrix qr, int startRow, int startCol) {
      for (var r = 0; r < 7; r++) {
        for (var c = 0; c < 7; c++) {
          final isBorder = r == 0 || r == 6 || c == 0 || c == 6;
          final isCore = r >= 2 && r <= 4 && c >= 2 && c <= 4;
          final expected = isBorder || isCore;
          if (qr.isDark(startRow + r, startCol + c) != expected) {
            return false;
          }
        }
      }
      return true;
    }

    test('encodes Zapi QR payloads with valid finder and dark modules', () {
      final qr1 = QrCodeEncoder.encode('zapi:ZP-4K8M9P2X');
      expect(qr1.version, equals(2));
      expect(qr1.size, equals(25));
      expect(isFinderPattern(qr1, 0, 0), isTrue);
      expect(isFinderPattern(qr1, 0, qr1.size - 7), isTrue);
      expect(isFinderPattern(qr1, qr1.size - 7, 0), isTrue);
      // Módulo escuro obrigatório em (4 * version + 9, 8)
      expect(qr1.isDark(4 * qr1.version + 9, 8), isTrue);

      final qrSmall = QrCodeEncoder.encode('ZP-4K8M9P2X');
      expect(qrSmall.version, equals(1));
      expect(qrSmall.size, equals(21));

      final qrLarge = QrCodeEncoder.encode(
        'zapi://add?id=ZP-4K8M9P2X&user=@usuario_zapi_muito_longo_1234',
      );
      expect(qrLarge.version, equals(4));
      expect(qrLarge.size, equals(33));
    });

    test('throws ArgumentError when payload exceeds 62 UTF-8 bytes', () {
      expect(
        () => QrCodeEncoder.encode('a' * 63),
        throwsArgumentError,
      );
    });
  });
}
