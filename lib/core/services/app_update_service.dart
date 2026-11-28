import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../utils/app_exceptions.dart';

enum UpdateNoteType {
  added,
  improved,
  fixed,
  other,
}

class UpdateNoteItem {
  const UpdateNoteItem({
    required this.type,
    required this.text,
  });

  final UpdateNoteType type;
  final String text;
}

class ReleaseChangelogEntry {
  const ReleaseChangelogEntry({
    required this.versionLabel,
    required this.buildNumber,
    required this.title,
    required this.notes,
  });

  final String versionLabel;
  final int buildNumber;
  final String title;
  final List<UpdateNoteItem> notes;
}

class AppReleaseUpdate {
  const AppReleaseUpdate({
    required this.versionLabel,
    required this.remoteBuildNumber,
    required this.currentBuildNumber,
    required this.currentVersionLabel,
    required this.title,
    required this.notes,
    required this.apkDownloadUrl,
    required this.apkFileName,
    this.apkSha256Url,
    this.releaseHistory = const [],
  });

  final String versionLabel;
  final int remoteBuildNumber;
  final int currentBuildNumber;
  final String currentVersionLabel;
  final String title;
  final List<UpdateNoteItem> notes;
  final String apkDownloadUrl;
  final String apkFileName;
  final String? apkSha256Url;
  final List<ReleaseChangelogEntry> releaseHistory;
}

class AppUpdateService {
  AppUpdateService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(minutes: 4),
                sendTimeout: const Duration(seconds: 12),
              ),
            );

  static const String _releasesEndpoint =
      'https://api.github.com/repos/m4crazy999-oss/zapi/releases';
  static const String _latestReleaseEndpoint =
      'https://api.github.com/repos/m4crazy999-oss/zapi/releases/latest';
  static const int _maxPagesToFetch = 5;
  static const int _pageSize = 100;
  static const Duration _autoCheckCooldown = Duration(minutes: 10);

  static const Map<String, String> _requestHeaders = {
    'Accept': 'application/vnd.github+json',
    'Cache-Control': 'no-cache, no-store',
    'Pragma': 'no-cache',
    'User-Agent': 'Zapi-Android-App',
  };

  final Dio _dio;
  bool _isChecking = false;
  DateTime? _lastAutoCheckAt;

  Future<String> getInstalledVersionLabel() async {
    final info = await PackageInfo.fromPlatform();
    if (info.buildNumber.isNotEmpty) {
      return '${info.version} (${info.buildNumber})';
    }
    return info.version;
  }

  /// Verifica se há versão mais nova no GitHub Releases com cooldown para
  /// checagens automáticas em foreground (evita estourar rate limit da API).
  Future<AppReleaseUpdate?> checkForUpdate({bool throwOnError = false}) async {
    if (_isChecking) return null;
    if (!throwOnError && _lastAutoCheckAt != null) {
      final elapsed = DateTime.now().difference(_lastAutoCheckAt!);
      if (elapsed < _autoCheckCooldown) {
        return null;
      }
    }

    _isChecking = true;
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(packageInfo.buildNumber.trim()) ?? 0;
      final currentVersionLabel = packageInfo.version.trim().isNotEmpty
          ? packageInfo.version.trim()
          : '1.0.$currentBuild';

      final cacheBuster = DateTime.now().millisecondsSinceEpoch;
      var rateLimited = false;
      var releases = await _fetchPublishedReleases(
        currentBuild: currentBuild,
        cacheBuster: cacheBuster,
        onRateLimited: () => rateLimited = true,
      );

      if (rateLimited) {
        _lastAutoCheckAt = DateTime.now();
        if (throwOnError) {
          throw const AppException(
            'Limite de consultas ao servidor atingido. Aguarde alguns minutos e tente novamente.',
          );
        }
        return null;
      }

      if (releases.isEmpty) {
        final latestFallback = await _fetchLatestFallback(cacheBuster);
        if (latestFallback != null) {
          releases = [latestFallback];
        }
      }

      _lastAutoCheckAt = DateTime.now();
      if (releases.isEmpty) return null;

      final newerReleases = releases
          .where((item) => item.buildNumber > currentBuild)
          .toList()
        ..sort((a, b) => b.buildNumber.compareTo(a.buildNumber));

      ParsedGitHubRelease? targetRelease;
      for (final candidate in newerReleases) {
        if (candidate.apkDownloadUrl != null) {
          targetRelease = candidate;
          break;
        }
      }

      if (targetRelease == null) return null;

      final missedReleases = newerReleases
          .where((item) => item.buildNumber <= targetRelease!.buildNumber)
          .toList();

      final aggregated = buildCumulativeChangelogEntries(missedReleases);

      return AppReleaseUpdate(
        versionLabel: targetRelease.versionLabel,
        remoteBuildNumber: targetRelease.buildNumber,
        currentBuildNumber: currentBuild,
        currentVersionLabel: currentVersionLabel,
        title: aggregated.title,
        notes: aggregated.notes,
        apkDownloadUrl: targetRelease.apkDownloadUrl!,
        apkFileName: sanitizeApkFileName(targetRelease.apkFileName),
        apkSha256Url: targetRelease.apkSha256Url,
        releaseHistory: aggregated.history,
      );
    } on AppException {
      if (throwOnError) rethrow;
      return null;
    } on DioException catch (e) {
      if (_isRateLimitStatus(e.response?.statusCode)) {
        _lastAutoCheckAt = DateTime.now();
        if (throwOnError) {
          throw const AppException(
            'Limite de consultas ao servidor atingido. Aguarde alguns minutos e tente novamente.',
          );
        }
        return null;
      }
      if (throwOnError) {
        throw const AppException(
          'Não foi possível verificar atualizações agora. Verifique sua conexão e tente novamente.',
        );
      }
      return null;
    } catch (_) {
      if (throwOnError) {
        throw const AppException(
          'Não foi possível verificar atualizações agora. Verifique sua conexão e tente novamente.',
        );
      }
      return null;
    } finally {
      _isChecking = false;
    }
  }

  static bool _isRateLimitStatus(int? statusCode) {
    return statusCode == 403 || statusCode == 429;
  }

  Future<List<ParsedGitHubRelease>> _fetchPublishedReleases({
    required int currentBuild,
    required int cacheBuster,
    required VoidCallback onRateLimited,
  }) async {
    final collected = <ParsedGitHubRelease>[];

    try {
      for (var page = 1; page <= _maxPagesToFetch; page += 1) {
        final response = await _dio.get<List<dynamic>>(
          '$_releasesEndpoint?per_page=$_pageSize&page=$page&t=$cacheBuster',
          options: Options(headers: _requestHeaders),
        );

        final rawList = response.data;
        if (rawList == null || rawList.isEmpty) break;

        var lowestBuildOnPage = -1;
        for (final rawItem in rawList) {
          if (rawItem is! Map) continue;
          final parsed = parseGitHubReleaseMap(rawItem);
          if (parsed == null) continue;
          collected.add(parsed);
          if (lowestBuildOnPage == -1 ||
              parsed.buildNumber < lowestBuildOnPage) {
            lowestBuildOnPage = parsed.buildNumber;
          }
        }

        if (rawList.length < _pageSize) break;
        if (lowestBuildOnPage != -1 && lowestBuildOnPage <= currentBuild) {
          break;
        }
      }
    } on DioException catch (e) {
      if (_isRateLimitStatus(e.response?.statusCode)) {
        onRateLimited();
      }
    } catch (_) {
      // Se /releases falhar, o chamador faz fallback para /releases/latest.
    }

    return collected;
  }

  Future<ParsedGitHubRelease?> _fetchLatestFallback(int cacheBuster) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '$_latestReleaseEndpoint?t=$cacheBuster',
      options: Options(headers: _requestHeaders),
    );

    final data = response.data;
    if (data == null) return null;
    return parseGitHubReleaseMap(data);
  }

  @visibleForTesting
  static ParsedGitHubRelease? parseGitHubReleaseMap(
    Map<dynamic, dynamic> data,
  ) {
    if (data['draft'] == true || data['prerelease'] == true) return null;

    final tagName = (data['tag_name'] as String?)?.trim() ?? '';
    final buildNumber = extractBuildNumberForTag(tagName);
    if (buildNumber == null) return null;

    final assets = data['assets'];
    String? apkUrl;
    var apkName = 'zapi-$tagName.apk';
    final sha256Assets = <String, String>{};

    if (assets is List) {
      for (final rawAsset in assets) {
        if (rawAsset is! Map) continue;
        final name = (rawAsset['name'] as String?)?.trim() ?? '';
        final url = (rawAsset['browser_download_url'] as String?)?.trim() ?? '';
        if (!isSafeHttpsUrl(url)) continue;
        final lower = name.toLowerCase();
        if (lower.endsWith('.apk') && apkUrl == null) {
          apkUrl = url;
          apkName = name;
        } else if (lower.endsWith('.apk.sha256')) {
          sha256Assets[lower] = url;
        }
      }
    }

    final expectedShaName = '${apkName.toLowerCase()}.sha256';
    final apkSha256Url = sha256Assets[expectedShaName] ??
        (sha256Assets.isNotEmpty ? sha256Assets.values.first : null);

    final body = (data['body'] as String?) ?? '';
    return ParsedGitHubRelease(
      versionLabel: formatVersionLabelForTag(tagName),
      buildNumber: buildNumber,
      body: body,
      apkDownloadUrl: apkUrl,
      apkFileName: apkName,
      apkSha256Url: apkSha256Url,
    );
  }

  @visibleForTesting
  static CumulativeChangelogResult buildCumulativeChangelogEntries(
    List<ParsedGitHubRelease> missedReleases,
  ) {
    final sorted = [...missedReleases]
      ..sort((a, b) => b.buildNumber.compareTo(a.buildNumber));

    final seenKeys = <String>{};
    final history = <ReleaseChangelogEntry>[];
    final flatNotes = <UpdateNoteItem>[];
    String? primaryTitle;

    for (final release in sorted) {
      final parsed = parseReleaseNotesBody(release.body);
      primaryTitle ??= parsed.title;

      final uniqueForRelease = <UpdateNoteItem>[];
      for (final note in parsed.notes) {
        final key = '${note.type.name}:${note.text.trim().toLowerCase()}';
        if (seenKeys.add(key)) {
          uniqueForRelease.add(note);
        }
      }

      if (uniqueForRelease.isEmpty && parsed.notes.isEmpty) {
        final titleText = parsed.title.trim();
        if (titleText.isNotEmpty) {
          final fallbackKey = 'other:${titleText.toLowerCase()}';
          if (seenKeys.add(fallbackKey)) {
            uniqueForRelease.add(
              UpdateNoteItem(type: UpdateNoteType.other, text: titleText),
            );
          }
        }
      }

      if (uniqueForRelease.isNotEmpty) {
        history.add(
          ReleaseChangelogEntry(
            versionLabel: release.versionLabel,
            buildNumber: release.buildNumber,
            title: parsed.title,
            notes: uniqueForRelease,
          ),
        );
        flatNotes.addAll(uniqueForRelease);
      }
    }

    return CumulativeChangelogResult(
      title: primaryTitle ?? 'Novidades e melhorias no Zapi',
      notes: flatNotes,
      history: history,
    );
  }

  /// Baixa o arquivo de atualização para a pasta temporária do app.
  Future<String> downloadApk({
    required AppReleaseUpdate update,
    required void Function(double progress) onProgress,
    CancelToken? cancelToken,
  }) async {
    if (!isSafeHttpsUrl(update.apkDownloadUrl)) {
      throw const AppException('Endereço de atualização inválido.');
    }

    try {
      final tempDir = await getTemporaryDirectory();
      final updatesDir = Directory(p.join(tempDir.path, 'zapi_updates'));
      if (!await updatesDir.exists()) {
        await updatesDir.create(recursive: true);
      }

      final targetPath = p.join(updatesDir.path, update.apkFileName);
      final targetFile = File(targetPath);
      if (await targetFile.exists()) {
        await targetFile.delete();
      }

      await _dio.download(
        update.apkDownloadUrl,
        targetPath,
        cancelToken: cancelToken,
        onReceiveProgress: (received, total) {
          if (total > 0) {
            onProgress((received / total).clamp(0.0, 1.0));
          } else {
            onProgress(-1);
          }
        },
      );

      if (!await targetFile.exists() || await targetFile.length() == 0) {
        throw const AppException('O arquivo de atualização veio vazio.');
      }

      if (update.apkSha256Url != null && isSafeHttpsUrl(update.apkSha256Url!)) {
        final shaResponse = await _dio.get<String>(
          update.apkSha256Url!,
          cancelToken: cancelToken,
          options: Options(
            responseType: ResponseType.plain,
            headers: _requestHeaders,
          ),
        );
        final expectedSha = parseSha256Hex(shaResponse.data ?? '');
        if (expectedSha == null) {
          await targetFile.delete().catchError((_) => targetFile);
          throw const AppException(
            'Não foi possível ler a assinatura SHA-256 da atualização.',
          );
        }
        final actualSha = await _computeFileSha256(targetFile);
        if (actualSha != expectedSha) {
          await targetFile.delete().catchError((_) => targetFile);
          throw const AppException(
            'A verificação de integridade (SHA-256) da atualização falhou.',
          );
        }
      }

      return targetPath;
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        throw const AppException('Download da atualização cancelado.');
      }
      throw const AppException(
        'Não foi possível baixar a atualização. Verifique sua conexão e tente novamente.',
      );
    } catch (e) {
      if (e is AppException) rethrow;
      throw const AppException(
        'Não foi possível baixar a atualização. Tente novamente em instantes.',
      );
    }
  }

  @visibleForTesting
  static int? extractBuildNumberForTag(String tagName) {
    final match = RegExp(r'(\d+)$').firstMatch(tagName);
    if (match == null) return null;
    return int.tryParse(match.group(1)!);
  }

  @visibleForTesting
  static String formatVersionLabelForTag(String tagName) {
    final clean = tagName.trim();
    if (clean.startsWith('v') || clean.startsWith('V')) {
      return clean.substring(1);
    }
    return clean;
  }

  @visibleForTesting
  static bool isSafeHttpsUrl(String url) {
    final uri = Uri.tryParse(url);
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  @visibleForTesting
  static String sanitizeApkFileName(String raw) {
    final clean = raw.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return clean.toLowerCase().endsWith('.apk') ? clean : '$clean.apk';
  }

  @visibleForTesting
  static ParsedReleaseNotesResult parseReleaseNotesBody(String rawBody) {
    final lines = rawBody.split(RegExp(r'\r?\n'));
    String? title;
    final notes = <UpdateNoteItem>[];

    final mandatoryRegex = RegExp(
      r'^OBRIGAT[ÓO]RIA\s*:\s*sim\b',
      caseSensitive: false,
    );

    for (final rawLine in lines) {
      var line = rawLine.trim();
      if (line.isEmpty) continue;
      if (mandatoryRegex.hasMatch(line)) continue;

      final isBullet = line.startsWith('- ') || line.startsWith('* ');
      if (!isBullet && title == null) {
        line = line.replaceFirst(RegExp(r'^#+\s*'), '').trim();
        if (line.isNotEmpty) {
          title = line;
        }
        continue;
      }

      final content = isBullet ? line.substring(2).trim() : line;
      if (content.isEmpty) continue;

      notes.add(_classifyNote(content));
    }

    return ParsedReleaseNotesResult(
      title: title ?? 'Novidades e melhorias no Zapi',
      notes: notes,
    );
  }

  static UpdateNoteItem _classifyNote(String line) {
    final lower = line.toLowerCase();
    if (lower.startsWith('novo:')) {
      return UpdateNoteItem(
        type: UpdateNoteType.added,
        text: line.substring(5).trim(),
      );
    }
    if (lower.startsWith('melhorado:')) {
      return UpdateNoteItem(
        type: UpdateNoteType.improved,
        text: line.substring(10).trim(),
      );
    }
    if (lower.startsWith('corrigido:')) {
      return UpdateNoteItem(
        type: UpdateNoteType.fixed,
        text: line.substring(10).trim(),
      );
    }
    return UpdateNoteItem(type: UpdateNoteType.other, text: line);
  }

  @visibleForTesting
  static String? parseSha256Hex(String raw) {
    final match = RegExp(r'\b([a-fA-F0-9]{64})\b').firstMatch(raw.trim());
    return match?.group(1)?.toLowerCase();
  }

  @visibleForTesting
  static String sha256DigestOfBytes(List<int> bytes) {
    final sink = _Sha256Accumulator()..add(bytes);
    return sink.digestHex();
  }

  Future<String> _computeFileSha256(File file) async {
    final sink = _Sha256Accumulator();
    await for (final chunk in file.openRead()) {
      sink.add(chunk);
    }
    return sink.digestHex();
  }
}

class _Sha256Accumulator {
  static const List<int> _k = <int>[
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
    0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
    0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
    0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
    0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
    0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];

  int _h0 = 0x6a09e667;
  int _h1 = 0xbb67ae85;
  int _h2 = 0x3c6ef372;
  int _h3 = 0xa54ff53a;
  int _h4 = 0x510e527f;
  int _h5 = 0x9b05688c;
  int _h6 = 0x1f83d9ab;
  int _h7 = 0x5be0cd19;

  final Uint8List _block = Uint8List(64);
  final Uint32List _w = Uint32List(64);
  int _blockLen = 0;
  int _totalBytes = 0;

  static int _rotr(int x, int n) => ((x >>> n) | (x << (32 - n))) & 0xffffffff;

  void add(List<int> data) {
    if (data.isEmpty) return;
    _totalBytes += data.length;
    var offset = 0;
    if (_blockLen > 0) {
      final needed = 64 - _blockLen;
      final take = data.length < needed ? data.length : needed;
      _block.setRange(_blockLen, _blockLen + take, data, 0);
      _blockLen += take;
      offset += take;
      if (_blockLen == 64) {
        _processBlock(_block, 0);
        _blockLen = 0;
      }
    }
    while (offset + 64 <= data.length) {
      _processBlock(data, offset);
      offset += 64;
    }
    if (offset < data.length) {
      final rem = data.length - offset;
      _block.setRange(0, rem, data, offset);
      _blockLen = rem;
    }
  }

  void _processBlock(List<int> src, int offset) {
    for (var i = 0; i < 16; i++) {
      final b = offset + i * 4;
      _w[i] = ((src[b] & 0xff) << 24) |
          ((src[b + 1] & 0xff) << 16) |
          ((src[b + 2] & 0xff) << 8) |
          (src[b + 3] & 0xff);
    }
    for (var i = 16; i < 64; i++) {
      final s0 =
          _rotr(_w[i - 15], 7) ^ _rotr(_w[i - 15], 18) ^ (_w[i - 15] >>> 3);
      final s1 =
          _rotr(_w[i - 2], 17) ^ _rotr(_w[i - 2], 19) ^ (_w[i - 2] >>> 10);
      _w[i] = (_w[i - 16] + s0 + _w[i - 7] + s1) & 0xffffffff;
    }

    var a = _h0;
    var b = _h1;
    var c = _h2;
    var d = _h3;
    var e = _h4;
    var f = _h5;
    var g = _h6;
    var h = _h7;

    for (var i = 0; i < 64; i++) {
      final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
      final ch = (e & f) ^ ((~e) & g);
      final temp1 = (h + s1 + ch + _k[i] + _w[i]) & 0xffffffff;
      final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (s0 + maj) & 0xffffffff;

      h = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xffffffff;
    }

    _h0 = (_h0 + a) & 0xffffffff;
    _h1 = (_h1 + b) & 0xffffffff;
    _h2 = (_h2 + c) & 0xffffffff;
    _h3 = (_h3 + d) & 0xffffffff;
    _h4 = (_h4 + e) & 0xffffffff;
    _h5 = (_h5 + f) & 0xffffffff;
    _h6 = (_h6 + g) & 0xffffffff;
    _h7 = (_h7 + h) & 0xffffffff;
  }

  String digestHex() {
    _block[_blockLen++] = 0x80;
    if (_blockLen > 56) {
      _block.fillRange(_blockLen, 64, 0);
      _processBlock(_block, 0);
      _blockLen = 0;
    }
    _block.fillRange(_blockLen, 56, 0);
    final bitLen = _totalBytes * 8;
    final view = ByteData.sublistView(_block);
    view.setUint32(56, (bitLen ~/ 0x100000000) & 0xffffffff);
    view.setUint32(60, bitLen & 0xffffffff);
    _processBlock(_block, 0);

    final words = [_h0, _h1, _h2, _h3, _h4, _h5, _h6, _h7];
    final buf = StringBuffer();
    for (final word in words) {
      buf.write(word.toRadixString(16).padLeft(8, '0'));
    }
    return buf.toString();
  }
}

class ParsedGitHubRelease {
  const ParsedGitHubRelease({
    required this.versionLabel,
    required this.buildNumber,
    required this.body,
    required this.apkDownloadUrl,
    required this.apkFileName,
    this.apkSha256Url,
  });

  final String versionLabel;
  final int buildNumber;
  final String body;
  final String? apkDownloadUrl;
  final String apkFileName;
  final String? apkSha256Url;
}

class ParsedReleaseNotesResult {
  const ParsedReleaseNotesResult({
    required this.title,
    required this.notes,
  });

  final String title;
  final List<UpdateNoteItem> notes;
}

class CumulativeChangelogResult {
  const CumulativeChangelogResult({
    required this.title,
    required this.notes,
    required this.history,
  });

  final String title;
  final List<UpdateNoteItem> notes;
  final List<ReleaseChangelogEntry> history;
}

final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  return AppUpdateService();
});

final appVersionLabelProvider = FutureProvider<String>((ref) async {
  return ref.watch(appUpdateServiceProvider).getInstalledVersionLabel();
});
