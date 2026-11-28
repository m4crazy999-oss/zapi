import 'package:flutter_test/flutter_test.dart';
import 'package:zapi/core/utils/rich_text_parser.dart';

void main() {
  group('RichTextParser', () {
    test('parses markdown formatting, spoilers, code, and links', () {
      const input =
          'Oi **mundo** _italico_ ~~risca~~ `code()` ||segredo|| https://zapi.app/chat.';
      final tokens = RichTextParser.parse(input);

      expect(
        tokens.any(
          (t) => t.kind == RichTokenKind.bold && t.text == 'mundo',
        ),
        isTrue,
      );
      expect(
        tokens.any(
          (t) => t.kind == RichTokenKind.italic && t.text == 'italico',
        ),
        isTrue,
      );
      expect(
        tokens.any(
          (t) => t.kind == RichTokenKind.strikethrough && t.text == 'risca',
        ),
        isTrue,
      );
      expect(
        tokens.any(
          (t) => t.kind == RichTokenKind.code && t.text == 'code()',
        ),
        isTrue,
      );
      expect(
        tokens.any(
          (t) => t.kind == RichTokenKind.spoiler && t.text == 'segredo',
        ),
        isTrue,
      );
      expect(
        tokens.any(
          (t) =>
              t.kind == RichTokenKind.link &&
              t.url == 'https://zapi.app/chat',
        ),
        isTrue,
      );
      expect(tokens.last.kind, equals(RichTokenKind.plain));
      expect(tokens.last.text, equals('.'));
    });

    test('toPlainPreview strips formatting and masks spoiler text', () {
      const input = 'Veja **isso** e ||não conte|| em `zapi`';
      expect(
        RichTextParser.toPlainPreview(input),
        equals('Veja isso e [spoiler] em zapi'),
      );
    });
  });
}
