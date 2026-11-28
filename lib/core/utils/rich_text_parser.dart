enum RichTokenKind {
  plain,
  bold,
  italic,
  strikethrough,
  code,
  spoiler,
  link,
}

class RichTextToken {
  const RichTextToken({
    required this.kind,
    required this.text,
    this.url,
  });

  final RichTokenKind kind;
  final String text;
  final String? url;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is RichTextToken &&
            other.kind == kind &&
            other.text == text &&
            other.url == url;
  }

  @override
  int get hashCode => Object.hash(kind, text, url);
}

class RichTextParser {
  RichTextParser._();

  static final RegExp _tokenPattern = RegExp(
    r'(https?:\/\/[^\s<>()]+|\|\|.+?\|\||\*\*[^*\n]+?\*\*|\*[^*\n]+?\*|_[^_\n]+?_|~~[^~\n]+?~~|`[^`\n]+?`)',
  );

  static final RegExp _trailingPunctuation = RegExp(r'[.,!?;:]+$');

  static List<RichTextToken> parse(String input) {
    if (input.isEmpty) return const [];

    final tokens = <RichTextToken>[];
    var cursor = 0;

    for (final match in _tokenPattern.allMatches(input)) {
      if (match.start > cursor) {
        tokens.add(
          RichTextToken(
            kind: RichTokenKind.plain,
            text: input.substring(cursor, match.start),
          ),
        );
      }

      final raw = match.group(0)!;
      if (raw.startsWith('http://') || raw.startsWith('https://')) {
        var cleanUrl = raw;
        var trailing = '';
        final punct = _trailingPunctuation.firstMatch(raw);
        if (punct != null && punct.start > 7) {
          cleanUrl = raw.substring(0, punct.start);
          trailing = raw.substring(punct.start);
        }
        tokens.add(
          RichTextToken(
            kind: RichTokenKind.link,
            text: cleanUrl,
            url: cleanUrl,
          ),
        );
        if (trailing.isNotEmpty) {
          tokens.add(RichTextToken(kind: RichTokenKind.plain, text: trailing));
        }
      } else if (raw.startsWith('||') && raw.endsWith('||') && raw.length > 4) {
        tokens.add(
          RichTextToken(
            kind: RichTokenKind.spoiler,
            text: raw.substring(2, raw.length - 2),
          ),
        );
      } else if (raw.startsWith('**') && raw.endsWith('**') && raw.length > 4) {
        tokens.add(
          RichTextToken(
            kind: RichTokenKind.bold,
            text: raw.substring(2, raw.length - 2),
          ),
        );
      } else if (raw.startsWith('*') && raw.endsWith('*') && raw.length > 2) {
        tokens.add(
          RichTextToken(
            kind: RichTokenKind.bold,
            text: raw.substring(1, raw.length - 1),
          ),
        );
      } else if (raw.startsWith('_') && raw.endsWith('_') && raw.length > 2) {
        tokens.add(
          RichTextToken(
            kind: RichTokenKind.italic,
            text: raw.substring(1, raw.length - 1),
          ),
        );
      } else if (raw.startsWith('~~') && raw.endsWith('~~') && raw.length > 4) {
        tokens.add(
          RichTextToken(
            kind: RichTokenKind.strikethrough,
            text: raw.substring(2, raw.length - 2),
          ),
        );
      } else if (raw.startsWith('`') && raw.endsWith('`') && raw.length > 2) {
        tokens.add(
          RichTextToken(
            kind: RichTokenKind.code,
            text: raw.substring(1, raw.length - 1),
          ),
        );
      } else {
        tokens.add(RichTextToken(kind: RichTokenKind.plain, text: raw));
      }

      cursor = match.end;
    }

    if (cursor < input.length) {
      tokens.add(
        RichTextToken(
          kind: RichTokenKind.plain,
          text: input.substring(cursor),
        ),
      );
    }

    return tokens;
  }

  /// Remove marcadores visuais e oculta conteúdo ||spoiler|| para previews
  /// de lista de conversas, citações e notificações.
  static String toPlainPreview(String input) {
    final tokens = parse(input);
    final buffer = StringBuffer();
    for (final token in tokens) {
      if (token.kind == RichTokenKind.spoiler) {
        buffer.write('[spoiler]');
      } else {
        buffer.write(token.text);
      }
    }
    return buffer.toString();
  }
}
