import 'package:flutter_test/flutter_test.dart';
import 'package:zapi/core/utils/app_exceptions.dart';
import 'package:zapi/core/utils/media_chunk_helper.dart';

void main() {
  group('MediaChunkHelper', () {
    test('shouldChunk checks single-doc base64 threshold', () {
      expect(MediaChunkHelper.shouldChunk('abc', singleDocMaxChars: 5), isFalse);
      expect(
        MediaChunkHelper.shouldChunk('abcdef', singleDocMaxChars: 5),
        isTrue,
      );
    });

    test('splitBase64 and reassembleChunks round-trip out-of-order chunks', () {
      final payload = List.generate(125, (i) => String.fromCharCode(65 + (i % 26))).join();
      final parts = MediaChunkHelper.splitBase64(
        payload,
        chunkSize: 30,
        maxChunks: 10,
      );
      expect(parts.length, equals(5));

      final shuffled = [
        (index: 3, data: parts[3]),
        (index: 0, data: parts[0]),
        (index: 4, data: parts[4]),
        (index: 1, data: parts[1]),
        (index: 2, data: parts[2]),
      ];

      final reassembled = MediaChunkHelper.reassembleChunks(
        shuffled,
        expectedCount: parts.length,
      );
      expect(reassembled, equals(payload));
    });

    test('throws AppException on exceeding maxChunks or missing chunk', () {
      expect(
        () => MediaChunkHelper.splitBase64(
          'abcdefghijk',
          chunkSize: 2,
          maxChunks: 3,
        ),
        throwsA(isA<AppException>()),
      );

      expect(
        () => MediaChunkHelper.reassembleChunks(
          [(index: 0, data: 'aaa'), (index: 2, data: 'ccc')],
          expectedCount: 3,
        ),
        throwsA(isA<AppException>()),
      );
    });
  });
}
