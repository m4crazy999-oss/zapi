import '../constants/app_constants.dart';
import 'app_exceptions.dart';

class MediaChunkHelper {
  MediaChunkHelper._();

  static bool shouldChunk(
    String base64Payload, {
    int singleDocMaxChars = AppConstants.firestoreMediaSingleDocMaxBase64Chars,
  }) {
    return base64Payload.length > singleDocMaxChars;
  }

  static List<String> splitBase64(
    String base64Payload, {
    int chunkSize = AppConstants.firestoreMediaChunkSizeChars,
    int maxChunks = AppConstants.firestoreMediaMaxChunks,
  }) {
    if (base64Payload.isEmpty) {
      throw const AppException('Dados de mídia vazios.');
    }
    if (chunkSize <= 0) {
      throw const AppException('Tamanho de bloco inválido.');
    }

    final chunks = <String>[];
    for (var start = 0; start < base64Payload.length; start += chunkSize) {
      final end = (start + chunkSize).clamp(0, base64Payload.length);
      chunks.add(base64Payload.substring(start, end));
      if (chunks.length > maxChunks) {
        throw const AppException(
          'A mídia ultrapassa o limite máximo suportado pelo Zapi.',
        );
      }
    }
    return chunks;
  }

  static String reassembleChunks(
    List<({int index, String data})> chunks, {
    required int expectedCount,
  }) {
    if (expectedCount <= 0 || chunks.length != expectedCount) {
      throw const AppException(
        'Mídia incompleta ou ainda sendo sincronizada. Tente novamente.',
      );
    }

    final sorted = List<({int index, String data})>.from(chunks)
      ..sort((a, b) => a.index.compareTo(b.index));

    final buffer = StringBuffer();
    for (var i = 0; i < expectedCount; i++) {
      if (sorted[i].index != i || sorted[i].data.isEmpty) {
        throw const AppException(
          'Um bloco desta mídia está ausente ou corrompido.',
        );
      }
      buffer.write(sorted[i].data);
    }
    return buffer.toString();
  }
}
