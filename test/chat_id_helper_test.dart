import 'package:flutter_test/flutter_test.dart';
import 'package:zapi/core/utils/chat_id_helper.dart';

void main() {
  group('ChatIdHelper', () {
    test('orders participants lexicographically regardless of call order', () {
      expect(
        ChatIdHelper.sortedParticipants('uid_b', 'uid_a'),
        equals(const ['uid_a', 'uid_b']),
      );
      expect(
        ChatIdHelper.sortedParticipants('uid_a', 'uid_b'),
        equals(const ['uid_a', 'uid_b']),
      );
    });

    test('produces symmetric direct chat IDs', () {
      final first = ChatIdHelper.buildDirectChatId('zulu', 'alpha');
      final second = ChatIdHelper.buildDirectChatId('alpha', 'zulu');
      expect(first, equals('alpha_zulu'));
      expect(second, equals(first));
    });
  });
}
