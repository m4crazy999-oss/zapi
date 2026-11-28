import 'dart:math';

class PublicIdHelper {
  PublicIdHelper._();

  static const String prefix = 'ZP-';
  static const int codeLength = 8;

  // Alfabeto sem caracteres ambíguos (sem 0, O, I, 1, L) para facilitar leitura por voz.
  static const String _alphabet = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';

  static final RegExp _publicIdRegex = RegExp(
    r'^ZP-[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{8}$',
  );

  static final Random _secureRandom = Random.secure();

  /// Gera um ID público único no formato ZP-XXXXXXXX.
  static String generate() {
    final buffer = StringBuffer(prefix);
    for (var i = 0; i < codeLength; i++) {
      buffer.write(_alphabet[_secureRandom.nextInt(_alphabet.length)]);
    }
    return buffer.toString();
  }

  /// Normaliza o texto digitado pelo usuário para maiúsculas (ex: "zp-4k8m9p2x" -> "ZP-4K8M9P2X").
  static String normalize(String input) {
    final cleaned = input.trim().toUpperCase().replaceAll(' ', '');
    if (cleaned.startsWith('ZP') &&
        !cleaned.startsWith(prefix) &&
        cleaned.length == 2 + codeLength) {
      return '$prefix${cleaned.substring(2)}';
    }
    return cleaned;
  }

  /// Indica se a entrada parece ser um ID Zapi (começa com ZP- ou ZP).
  static bool looksLikePublicId(String input) {
    final upper = input.trim().toUpperCase();
    return upper.startsWith(prefix) ||
        (upper.startsWith('ZP') && upper.length >= 3);
  }

  /// Verifica se a string já normalizada segue exatamente o padrão ZP-XXXXXXXX.
  static bool isValid(String input) {
    return _publicIdRegex.hasMatch(normalize(input));
  }

  /// Extrai um ID ZP-XXXXXXXX ou @usuário de links `zapi://`, QR codes (`zapi:ZP-...`) ou mensagens coladas.
  static String extractSearchIdentifier(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';

    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.scheme.toLowerCase() == 'zapi') {
      final param =
          uri.queryParameters['id'] ?? uri.queryParameters['user'] ?? '';
      if (param.trim().isNotEmpty) {
        return extractSearchIdentifier(param);
      }
      final tail = uri.pathSegments.isNotEmpty
          ? uri.pathSegments.last
          : uri.host;
      if (tail.trim().isNotEmpty &&
          tail.toLowerCase() != 'add' &&
          tail.toLowerCase() != 'contact') {
        return extractSearchIdentifier(tail);
      }
    }

    final idMatch = RegExp(
      r'ZP-?[23456789ABCDEFGHJKMNPQRSTUVWXYZ]{8}',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (idMatch != null) {
      return normalize(idMatch.group(0)!);
    }

    final userMatch = RegExp(
      r'@[a-z0-9._]{3,24}',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (userMatch != null) {
      return userMatch.group(0)!.toLowerCase();
    }

    if (trimmed.toLowerCase().startsWith('zapi:')) {
      return trimmed.substring(5).trim();
    }

    return trimmed;
  }
}
