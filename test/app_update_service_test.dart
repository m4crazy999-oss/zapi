import 'package:flutter_test/flutter_test.dart';
import 'package:zapi/core/services/app_update_service.dart';

void main() {
  group('AppUpdateService helpers', () {
    test('extracts build numbers and formats version labels from tags', () {
      expect(AppUpdateService.extractBuildNumberForTag('v1.0.12'), equals(12));
      expect(AppUpdateService.extractBuildNumberForTag('1.0.5'), equals(5));
      expect(AppUpdateService.extractBuildNumberForTag('release'), isNull);
      expect(
        AppUpdateService.formatVersionLabelForTag('V1.0.12'),
        equals('1.0.12'),
      );
    });

    test('validates HTTPS URLs and sanitizes APK filenames', () {
      expect(
        AppUpdateService.isSafeHttpsUrl('https://github.com/org/repo/app.apk'),
        isTrue,
      );
      expect(
        AppUpdateService.isSafeHttpsUrl('http://github.com/org/repo/app.apk'),
        isFalse,
      );
      expect(
        AppUpdateService.sanitizeApkFileName('../zapi release?.exe'),
        equals('.._zapi_release_.exe.apk'),
      );
    });

    test('parses release notes and aggregates cumulative missed releases without duplicates', () {
      const older = ParsedGitHubRelease(
        versionLabel: '1.0.8',
        buildNumber: 8,
        body: 'Melhorias de câmera\n- Novo: Modo noturno\n- Corrigido: Vazamento de áudio',
        apkDownloadUrl: 'https://example.com/v8.apk',
        apkFileName: 'zapi-v1.0.8.apk',
      );
      const newer = ParsedGitHubRelease(
        versionLabel: '1.0.9',
        buildNumber: 9,
        body: 'QR Code real\nOBRIGATÓRIA: sim\n- Novo: QR Code\n- Novo: Modo noturno',
        apkDownloadUrl: 'https://example.com/v9.apk',
        apkFileName: 'zapi-v1.0.9.apk',
      );

      final result = AppUpdateService.buildCumulativeChangelogEntries(
        const [older, newer],
      );

      expect(result.title, equals('QR Code real'));
      expect(result.history.length, equals(2));
      expect(result.history.first.versionLabel, equals('1.0.9'));
      expect(result.notes.length, equals(3));
      expect(result.notes.first.type, equals(UpdateNoteType.added));
      expect(result.notes.first.text, equals('QR Code'));
    });

    test('ignores drafts and prereleases when parsing GitHub API maps', () {
      expect(
        AppUpdateService.parseGitHubReleaseMap({
          'draft': true,
          'tag_name': 'v1.0.10',
        }),
        isNull,
      );
      final parsed = AppUpdateService.parseGitHubReleaseMap({
        'draft': false,
        'prerelease': false,
        'tag_name': 'v1.0.10',
        'body': 'Notas\n- Corrigido: Teste',
        'assets': [
          {
            'name': 'zapi-v1.0.10.apk',
            'browser_download_url': 'https://example.com/zapi-v1.0.10.apk',
          },
          {
            'name': 'zapi-v1.0.10.apk.sha256',
            'browser_download_url':
                'https://example.com/zapi-v1.0.10.apk.sha256',
          },
        ],
      });
      expect(parsed, isNotNull);
      expect(parsed!.buildNumber, equals(10));
      expect(parsed.apkFileName, equals('zapi-v1.0.10.apk'));
      expect(
        parsed.apkSha256Url,
        equals('https://example.com/zapi-v1.0.10.apk.sha256'),
      );
    });

    test('computes RFC 6234 SHA-256 digests and parses .sha256 files', () {
      expect(
        AppUpdateService.sha256DigestOfBytes(const []),
        equals(
          'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
        ),
      );
      expect(
        AppUpdateService.sha256DigestOfBytes('abc'.codeUnits),
        equals(
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
        ),
      );
      expect(
        AppUpdateService.parseSha256Hex(
          'BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD  zapi-v1.0.10.apk\n',
        ),
        equals(
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
        ),
      );
      expect(AppUpdateService.parseSha256Hex('invalid-checksum'), isNull);
    });
  });
}
