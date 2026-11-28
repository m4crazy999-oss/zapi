import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/services/media_cache_service.dart';
import '../../../core/services/presence_service.dart';
import '../../../core/utils/app_exceptions.dart';
import '../../../core/utils/firebase_error_mapper.dart';
import '../../../core/utils/media_processor.dart';
import '../../auth/domain/app_user.dart';
import '../../stickers/domain/zapi_sticker.dart';
import '../domain/chat_message.dart';
import '../presentation/providers/chats_providers.dart';

class PendingMediaItem {
  const PendingMediaItem({
    required this.id,
    required this.chatId,
    required this.type,
    required this.sender,
    required this.recipient,
    required this.text,
    required this.clientCreatedAt,
    required this.localMediaPath,
    this.localThumbnailPath,
    this.thumbnailBase64,
    this.width,
    this.height,
    this.durationMs,
    this.sizeBytes,
    this.mimeType,
    this.fileName,
    this.replyTo,
    this.isForwarded = false,
    this.isViewOnce = false,
    this.chatExists = false,
    this.progress = 0.0,
    this.isFailed = false,
    this.isCanceled = false,
    this.errorMessage,
  });

  final String id;
  final String chatId;
  final String type;
  final AppUser sender;
  final AppUser recipient;
  final String text;
  final int clientCreatedAt;
  final String localMediaPath;
  final String? localThumbnailPath;
  final String? thumbnailBase64;
  final int? width;
  final int? height;
  final int? durationMs;
  final int? sizeBytes;
  final String? mimeType;
  final String? fileName;
  final ReplyQuote? replyTo;
  final bool isForwarded;
  final bool isViewOnce;
  final bool chatExists;
  final double progress;
  final bool isFailed;
  final bool isCanceled;
  final String? errorMessage;

  PendingMediaItem copyWith({
    String? localMediaPath,
    String? localThumbnailPath,
    String? thumbnailBase64,
    int? width,
    int? height,
    int? sizeBytes,
    double? progress,
    bool? isFailed,
    bool? isCanceled,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PendingMediaItem(
      id: id,
      chatId: chatId,
      type: type,
      sender: sender,
      recipient: recipient,
      text: text,
      clientCreatedAt: clientCreatedAt,
      localMediaPath: localMediaPath ?? this.localMediaPath,
      localThumbnailPath: localThumbnailPath ?? this.localThumbnailPath,
      thumbnailBase64: thumbnailBase64 ?? this.thumbnailBase64,
      width: width ?? this.width,
      height: height ?? this.height,
      durationMs: durationMs,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      mimeType: mimeType,
      fileName: fileName,
      replyTo: replyTo,
      isForwarded: isForwarded,
      isViewOnce: isViewOnce,
      chatExists: chatExists,
      progress: progress ?? this.progress,
      isFailed: isFailed ?? this.isFailed,
      isCanceled: isCanceled ?? this.isCanceled,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'chatId': chatId,
      'type': type,
      'sender': _userToJson(sender),
      'recipient': _userToJson(recipient),
      'text': text,
      'clientCreatedAt': clientCreatedAt,
      'localMediaPath': localMediaPath,
      'localThumbnailPath': localThumbnailPath,
      'thumbnailBase64': thumbnailBase64,
      'width': width,
      'height': height,
      'durationMs': durationMs,
      'sizeBytes': sizeBytes,
      'mimeType': mimeType,
      'fileName': fileName,
      'replyTo': replyTo?.toMap(),
      'isForwarded': isForwarded,
      'isViewOnce': isViewOnce,
      'chatExists': chatExists,
      'isFailed': isFailed,
      'errorMessage': errorMessage,
    };
  }

  static PendingMediaItem? fromJson(Map<String, dynamic> map) {
    final id = (map['id'] as String?) ?? '';
    final chatId = (map['chatId'] as String?) ?? '';
    final type = (map['type'] as String?) ?? '';
    final localMediaPath = (map['localMediaPath'] as String?) ?? '';
    final senderMap = map['sender'];
    final recipientMap = map['recipient'];
    if (id.isEmpty ||
        chatId.isEmpty ||
        type.isEmpty ||
        localMediaPath.isEmpty ||
        senderMap is! Map ||
        recipientMap is! Map) {
      return null;
    }

    final rawReply = map['replyTo'];
    return PendingMediaItem(
      id: id,
      chatId: chatId,
      type: type,
      sender: _userFromJson(Map<String, dynamic>.from(senderMap)),
      recipient: _userFromJson(Map<String, dynamic>.from(recipientMap)),
      text: (map['text'] as String?) ?? '',
      clientCreatedAt: (map['clientCreatedAt'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      localMediaPath: localMediaPath,
      localThumbnailPath: map['localThumbnailPath'] as String?,
      thumbnailBase64: map['thumbnailBase64'] as String?,
      width: (map['width'] as num?)?.toInt(),
      height: (map['height'] as num?)?.toInt(),
      durationMs: (map['durationMs'] as num?)?.toInt(),
      sizeBytes: (map['sizeBytes'] as num?)?.toInt(),
      mimeType: map['mimeType'] as String?,
      fileName: map['fileName'] as String?,
      replyTo: rawReply is Map
          ? ReplyQuote.fromMap(Map<String, dynamic>.from(rawReply))
          : null,
      isForwarded: (map['isForwarded'] as bool?) ?? false,
      isViewOnce: (map['isViewOnce'] as bool?) ?? false,
      chatExists: (map['chatExists'] as bool?) ?? false,
      progress: 0.0,
      isFailed: (map['isFailed'] as bool?) ?? true,
      isCanceled: false,
      errorMessage: map['errorMessage'] as String?,
    );
  }

  static Map<String, dynamic> _userToJson(AppUser u) {
    return {
      'uid': u.uid,
      'displayName': u.displayName,
      'username': u.username,
      'publicId': u.publicId,
      'about': u.about,
      'bannerPreset': u.bannerPreset,
      'photoUrl': u.photoUrl,
    };
  }

  static AppUser _userFromJson(Map<String, dynamic> map) {
    return AppUser(
      uid: (map['uid'] as String?) ?? '',
      displayName: (map['displayName'] as String?) ?? 'Usuário Zapi',
      username: (map['username'] as String?) ?? '',
      publicId: (map['publicId'] as String?) ?? '',
      about: (map['about'] as String?) ?? AppConstants.defaultAbout,
      bannerPreset:
          (map['bannerPreset'] as String?) ?? AppConstants.defaultBannerPreset,
      photoUrl: map['photoUrl'] as String?,
    );
  }

  ChatMessage toOptimisticMessage() {
    return ChatMessage(
      id: id,
      chatId: chatId,
      senderId: sender.uid,
      text: text,
      type: type,
      clientCreatedAt: DateTime.fromMillisecondsSinceEpoch(clientCreatedAt),
      status: isFailed ? MessageStatus.failed : MessageStatus.sending,
      hasPendingWrites: !isFailed,
      replyTo: replyTo,
      deletedFor: const [],
      deletedForEveryone: false,
      mediaId: id,
      thumbnailBase64: thumbnailBase64,
      width: width,
      height: height,
      durationMs: durationMs,
      sizeBytes: sizeBytes,
      mimeType: mimeType,
      fileName: fileName,
      isForwarded: isForwarded,
      isViewOnce: isViewOnce,
      localMediaPath: localMediaPath,
      localThumbnailPath: localThumbnailPath,
      isUploading: !isFailed,
      uploadProgress: progress,
      uploadFailed: isFailed,
      uploadError: errorMessage,
    );
  }
}

class MediaUploadManager
    extends Notifier<Map<String, List<PendingMediaItem>>> {
  static const _uuid = Uuid();
  bool _restored = false;
  Future<void> _persistChain = Future<void>.value();

  @override
  Map<String, List<PendingMediaItem>> build() {
    ref.listen<AsyncValue<bool>>(serverConnectionProvider, (prev, next) {
      final wasConnected = prev?.value;
      final isConnected = next.value ?? false;
      if (wasConnected == false && isConnected) {
        unawaited(retryFailedUploads());
      }
    });
    if (!_restored) {
      _restored = true;
      Future.microtask(_restorePersistedQueue);
    }
    return const {};
  }

  Future<File> _queueFile() async {
    final base = await getApplicationSupportDirectory();
    return File(p.join(base.path, 'zapi_pending_uploads.json'));
  }

  Future<void> _restorePersistedQueue() async {
    try {
      final file = await _queueFile();
      if (!await file.exists()) return;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;

      final restored = <String, List<PendingMediaItem>>{};
      for (final entry in decoded) {
        if (entry is! Map) continue;
        final item =
            PendingMediaItem.fromJson(Map<String, dynamic>.from(entry));
        if (item == null) continue;
        if (!File(item.localMediaPath).existsSync()) continue;
        final prepared = item.isFailed
            ? item
            : item.copyWith(
                isFailed: true,
                errorMessage: 'Envio interrompido. Toque para tentar de novo.',
              );
        final list = restored.putIfAbsent(prepared.chatId, () => []);
        if (!list.any((e) => e.id == prepared.id)) {
          list.add(prepared);
        }
      }

      if (!ref.mounted || restored.isEmpty) return;
      final merged = Map<String, List<PendingMediaItem>>.from(state);
      for (final entry in restored.entries) {
        final existing = List<PendingMediaItem>.from(merged[entry.key] ?? []);
        for (final item in entry.value) {
          if (!existing.any((e) => e.id == item.id)) {
            existing.add(item);
          }
        }
        merged[entry.key] = existing;
      }
      state = merged;

      if (ref.read(presenceServiceProvider).isServerConnected) {
        unawaited(retryFailedUploads());
      }
    } catch (_) {}
  }

  void _schedulePersist() {
    final snapshot = <Map<String, dynamic>>[];
    for (final list in state.values) {
      for (final item in list) {
        if (!item.isCanceled) {
          snapshot.add(item.toJson());
        }
      }
    }
    _persistChain = _persistChain.then((_) async {
      try {
        final file = await _queueFile();
        if (snapshot.isEmpty) {
          if (await file.exists()) {
            await file.delete();
          }
          return;
        }
        await file.writeAsString(jsonEncode(snapshot), flush: true);
      } catch (_) {}
    });
  }

  Future<void> retryFailedUploads() async {
    final failed = <({String chatId, String messageId})>[];
    for (final entry in state.entries) {
      for (final item in entry.value) {
        if (item.isFailed && !item.isCanceled) {
          failed.add((chatId: entry.key, messageId: item.id));
        }
      }
    }
    for (final item in failed) {
      if (!ref.mounted) return;
      await retryUpload(item.chatId, item.messageId);
    }
  }

  List<PendingMediaItem> pendingForChat(String chatId) {
    return state[chatId] ?? const [];
  }

  Future<void> enqueuePhotos({
    required String chatId,
    required AppUser sender,
    required AppUser recipient,
    required List<({String sourcePath, String caption})> photos,
    ReplyQuote? replyTo,
    bool isForwarded = false,
    bool isViewOnce = false,
    bool chatExists = false,
  }) async {
    var baseTimestamp = DateTime.now().millisecondsSinceEpoch;
    for (final photo in photos) {
      final messageId = _uuid.v4();
      final item = PendingMediaItem(
        id: messageId,
        chatId: chatId,
        type: MessageTypes.image,
        sender: sender,
        recipient: recipient,
        text: photo.caption.trim(),
        clientCreatedAt: baseTimestamp++,
        localMediaPath: photo.sourcePath,
        localThumbnailPath: photo.sourcePath,
        mimeType: 'image/jpeg',
        replyTo: replyTo,
        isForwarded: isForwarded,
        isViewOnce: isViewOnce,
        chatExists: chatExists,
      );
      _upsertItem(item);
      unawaited(_processAndUploadPhoto(item));
    }
  }

  Future<void> enqueueAudio({
    required String chatId,
    required AppUser sender,
    required AppUser recipient,
    required String filePath,
    required int durationMs,
    ReplyQuote? replyTo,
    bool isForwarded = false,
    bool isViewOnce = false,
    bool chatExists = false,
  }) async {
    final file = File(filePath);
    final sizeBytes = await file.exists() ? await file.length() : 0;
    if (sizeBytes <= 0) return;

    if (sizeBytes > AppConstants.maxChatAudioBytes ||
        sizeBytes * 4 > AppConstants.maxFirestoreMediaBase64Chars * 3) {
      throw const AppException(
        'O áudio ficou longo demais (máx. 2 MB / 4 min), grave um menor.',
      );
    }

    final messageId = _uuid.v4();
    final item = PendingMediaItem(
      id: messageId,
      chatId: chatId,
      type: MessageTypes.audio,
      sender: sender,
      recipient: recipient,
      text: '',
      clientCreatedAt: DateTime.now().millisecondsSinceEpoch,
      localMediaPath: filePath,
      durationMs: durationMs,
      sizeBytes: sizeBytes,
      mimeType: 'audio/mp4',
      replyTo: replyTo,
      isForwarded: isForwarded,
      isViewOnce: isViewOnce,
      chatExists: chatExists,
    );
    _upsertItem(item);
    unawaited(_uploadAudio(item));
  }

  Future<void> enqueueFile({
    required String chatId,
    required AppUser sender,
    required AppUser recipient,
    required String filePath,
    required String fileName,
    required String mimeType,
    required int sizeBytes,
    ReplyQuote? replyTo,
    bool isForwarded = false,
    bool isViewOnce = false,
    bool chatExists = false,
  }) async {
    if (sizeBytes <= 0) {
      throw const AppException('Esse arquivo está vazio e não pode ser enviado.');
    }
    if (sizeBytes > AppConstants.maxChatFileBytes ||
        sizeBytes * 4 > AppConstants.maxFirestoreMediaBase64Chars * 3) {
      throw const AppException(
        'Esse arquivo é grande demais. O máximo permitido é 4 MB.',
      );
    }

    final messageId = _uuid.v4();
    final item = PendingMediaItem(
      id: messageId,
      chatId: chatId,
      type: MessageTypes.file,
      sender: sender,
      recipient: recipient,
      text: '',
      clientCreatedAt: DateTime.now().millisecondsSinceEpoch,
      localMediaPath: filePath,
      sizeBytes: sizeBytes,
      mimeType: mimeType,
      fileName: fileName,
      replyTo: replyTo,
      isForwarded: isForwarded,
      isViewOnce: isViewOnce,
      chatExists: chatExists,
    );
    _upsertItem(item);
    unawaited(_uploadFile(item));
  }

  Future<void> enqueueVideo({
    required String chatId,
    required AppUser sender,
    required AppUser recipient,
    required String filePath,
    required int durationMs,
    required int sizeBytes,
    String caption = '',
    ReplyQuote? replyTo,
    bool isForwarded = false,
    bool isViewOnce = false,
    bool chatExists = false,
  }) async {
    if (sizeBytes <= 0 ||
        sizeBytes > AppConstants.maxChatVideoBytes ||
        sizeBytes * 4 > AppConstants.maxFirestoreMediaBase64Chars * 3) {
      throw const AppException(
        'Esse vídeo ficou pesado demais (máx. 3,5 MB). Corte um trecho menor.',
      );
    }

    final messageId = _uuid.v4();
    final item = PendingMediaItem(
      id: messageId,
      chatId: chatId,
      type: MessageTypes.video,
      sender: sender,
      recipient: recipient,
      text: caption.trim(),
      clientCreatedAt: DateTime.now().millisecondsSinceEpoch,
      localMediaPath: filePath,
      durationMs: durationMs,
      sizeBytes: sizeBytes,
      mimeType: 'video/mp4',
      replyTo: replyTo,
      isForwarded: isForwarded,
      isViewOnce: isViewOnce,
      chatExists: chatExists,
    );
    _upsertItem(item);
    unawaited(_uploadVideo(item));
  }

  Future<void> sendSticker({
    required String chatId,
    required AppUser sender,
    required AppUser recipient,
    required ZapiSticker sticker,
    required bool chatExists,
    ReplyQuote? replyTo,
    bool isForwarded = false,
  }) async {
    final messageId = _uuid.v4();
    final repo = ref.read(chatsRepositoryProvider);

    final rawBase64 = sticker.dataBase64?.trim() ?? '';
    if (rawBase64.isEmpty) {
      throw const AppException('Figurinha indisponível para envio.');
    }

    final bytes = base64Decode(rawBase64);
    if (bytes.length > AppConstants.maxStickerBytes) {
      throw const AppException(
        'Não foi possível enviar esta figurinha. Escolha outra.',
      );
    }

    final mimeType = sticker.mimeType ?? 'image/webp';
    await ref.read(mediaCacheServiceProvider).seedChatMediaBytes(
          chatId: chatId,
          mediaId: messageId,
          mimeType: mimeType,
          bytes: bytes,
        );

    await repo.sendMediaMessage(
      chatId: chatId,
      messageId: messageId,
      sender: sender,
      recipient: recipient,
      type: MessageTypes.sticker,
      mediaId: messageId,
      mediaDataBase64: rawBase64,
      width: AppConstants.stickerSizePx,
      height: AppConstants.stickerSizePx,
      mimeType: mimeType,
      sizeBytes: bytes.length,
      clientCreatedAt: DateTime.now().millisecondsSinceEpoch,
      knownChatExists: chatExists,
      replyTo: replyTo,
      isForwarded: isForwarded,
    );
  }

  Future<void> retryUpload(String chatId, String messageId) async {
    final item = _findItem(chatId, messageId);
    if (item == null) return;

    final reset = item.copyWith(
      progress: 0.0,
      isFailed: false,
      isCanceled: false,
      clearError: true,
    );
    _upsertItem(reset);

    if (reset.type == MessageTypes.image) {
      await _processAndUploadPhoto(reset);
    } else if (reset.type == MessageTypes.audio) {
      await _uploadAudio(reset);
    } else if (reset.type == MessageTypes.file) {
      await _uploadFile(reset);
    } else if (reset.type == MessageTypes.video) {
      await _uploadVideo(reset);
    }
  }

  Future<void> cancelUpload(String chatId, String messageId) async {
    final existing = _findItem(chatId, messageId);
    if (existing != null) {
      _upsertItem(existing.copyWith(isCanceled: true));
    }
    _removeItem(chatId, messageId);
    unawaited(
      ref
          .read(mediaCacheServiceProvider)
          .removeCachedChatMedia(chatId: chatId, mediaId: messageId),
    );
  }

  Future<void> _processAndUploadPhoto(PendingMediaItem initial) async {
    var current = initial;
    try {
      current = current.copyWith(progress: 0.15);
      _upsertItem(current);

      final processed =
          await MediaProcessor.prepareChatPhoto(current.localMediaPath);
      if (_isCanceled(current.chatId, current.id)) return;

      final mainBase64 = base64Encode(processed.imageBytes);
      final thumbBase64 = base64Encode(processed.thumbnailBytes);

      if (processed.sizeBytes > AppConstants.maxChatImageBytes ||
          mainBase64.length > AppConstants.maxFirestoreMediaBase64Chars) {
        throw const AppException(
          'A foto é muito grande (máx. 1,4 MB), tente escolher outra.',
        );
      }

      final cachedFile =
          await ref.read(mediaCacheServiceProvider).seedChatMediaBytes(
                chatId: current.chatId,
                mediaId: current.id,
                mimeType: 'image/jpeg',
                bytes: processed.imageBytes,
              );

      current = current.copyWith(
        localMediaPath: cachedFile.path,
        localThumbnailPath: processed.thumbnailPath,
        thumbnailBase64: thumbBase64,
        width: processed.width,
        height: processed.height,
        sizeBytes: processed.sizeBytes,
        progress: 0.72,
      );
      _upsertItem(current);

      if (_isCanceled(current.chatId, current.id)) return;

      await ref.read(chatsRepositoryProvider).sendMediaMessage(
            chatId: current.chatId,
            messageId: current.id,
            sender: current.sender,
            recipient: current.recipient,
            type: MessageTypes.image,
            text: current.text,
            mediaId: current.id,
            mediaDataBase64: mainBase64,
            thumbnailBase64: thumbBase64,
            width: current.width,
            height: current.height,
            sizeBytes: current.sizeBytes,
            mimeType: 'image/jpeg',
            clientCreatedAt: current.clientCreatedAt,
            knownChatExists: current.chatExists,
            replyTo: current.replyTo,
            isForwarded: current.isForwarded,
            isViewOnce: current.isViewOnce,
          );

      _removeItem(current.chatId, current.id);
    } catch (error) {
      if (_isCanceled(current.chatId, current.id)) return;
      final mapped = FirebaseErrorMapper.map(error);
      final latest = _findItem(current.chatId, current.id) ?? current;
      _upsertItem(
        latest.copyWith(
          isFailed: true,
          errorMessage: mapped.message,
        ),
      );
    }
  }

  Future<void> _uploadAudio(PendingMediaItem initial) async {
    var current = initial;
    try {
      current = current.copyWith(progress: 0.25);
      _upsertItem(current);

      final audioFile = File(current.localMediaPath);
      if (!await audioFile.exists()) {
        throw const AppException('Arquivo de áudio local não encontrado.');
      }

      final bytes = await audioFile.readAsBytes();
      final audioBase64 = base64Encode(bytes);

      if (bytes.length > AppConstants.maxChatAudioBytes ||
          audioBase64.length > AppConstants.maxFirestoreMediaBase64Chars) {
        throw const AppException(
          'O áudio ficou longo demais (máx. 2 MB), grave um menor.',
        );
      }

      if (_isCanceled(current.chatId, current.id)) return;

      final cachedFile =
          await ref.read(mediaCacheServiceProvider).seedChatMediaBytes(
                chatId: current.chatId,
                mediaId: current.id,
                mimeType: 'audio/mp4',
                bytes: bytes,
              );

      current = current.copyWith(
        localMediaPath: cachedFile.path,
        sizeBytes: bytes.length,
        progress: 0.72,
      );
      _upsertItem(current);

      await ref.read(chatsRepositoryProvider).sendMediaMessage(
            chatId: current.chatId,
            messageId: current.id,
            sender: current.sender,
            recipient: current.recipient,
            type: MessageTypes.audio,
            mediaId: current.id,
            mediaDataBase64: audioBase64,
            durationMs: current.durationMs,
            sizeBytes: bytes.length,
            mimeType: 'audio/mp4',
            clientCreatedAt: current.clientCreatedAt,
            knownChatExists: current.chatExists,
            replyTo: current.replyTo,
            isForwarded: current.isForwarded,
            isViewOnce: current.isViewOnce,
          );

      _removeItem(current.chatId, current.id);
    } catch (error) {
      if (_isCanceled(current.chatId, current.id)) return;
      final mapped = FirebaseErrorMapper.map(error);
      final latest = _findItem(current.chatId, current.id) ?? current;
      _upsertItem(
        latest.copyWith(
          isFailed: true,
          errorMessage: mapped.message,
        ),
      );
    }
  }

  Future<void> _uploadFile(PendingMediaItem initial) async {
    var current = initial;
    try {
      current = current.copyWith(progress: 0.25);
      _upsertItem(current);

      final file = File(current.localMediaPath);
      if (!await file.exists()) {
        throw const AppException('Arquivo local não encontrado.');
      }

      final bytes = await file.readAsBytes();
      final b64 = base64Encode(bytes);
      if (bytes.length > AppConstants.maxChatFileBytes ||
          b64.length > AppConstants.maxFirestoreMediaBase64Chars) {
        throw const AppException(
          'Esse arquivo é grande demais. O máximo permitido é 4 MB.',
        );
      }

      if (_isCanceled(current.chatId, current.id)) return;

      final cachedFile =
          await ref.read(mediaCacheServiceProvider).seedChatMediaBytes(
                chatId: current.chatId,
                mediaId: current.id,
                mimeType: current.mimeType ?? 'application/octet-stream',
                fileName: current.fileName,
                bytes: bytes,
              );

      current = current.copyWith(
        localMediaPath: cachedFile.path,
        sizeBytes: bytes.length,
        progress: 0.72,
      );
      _upsertItem(current);

      await ref.read(chatsRepositoryProvider).sendMediaMessage(
            chatId: current.chatId,
            messageId: current.id,
            sender: current.sender,
            recipient: current.recipient,
            type: MessageTypes.file,
            mediaId: current.id,
            mediaDataBase64: b64,
            sizeBytes: bytes.length,
            mimeType: current.mimeType ?? 'application/octet-stream',
            fileName: current.fileName,
            clientCreatedAt: current.clientCreatedAt,
            knownChatExists: current.chatExists,
            replyTo: current.replyTo,
            isForwarded: current.isForwarded,
            isViewOnce: current.isViewOnce,
          );

      _removeItem(current.chatId, current.id);
    } catch (error) {
      if (_isCanceled(current.chatId, current.id)) return;
      final mapped = FirebaseErrorMapper.map(error);
      final latest = _findItem(current.chatId, current.id) ?? current;
      _upsertItem(
        latest.copyWith(
          isFailed: true,
          errorMessage: mapped.message,
        ),
      );
    }
  }

  Future<void> _uploadVideo(PendingMediaItem initial) async {
    var current = initial;
    try {
      current = current.copyWith(progress: 0.25);
      _upsertItem(current);

      final file = File(current.localMediaPath);
      if (!await file.exists()) {
        throw const AppException('Arquivo de vídeo não encontrado.');
      }

      final bytes = await file.readAsBytes();
      final b64 = base64Encode(bytes);
      if (bytes.length > AppConstants.maxChatVideoBytes ||
          b64.length > AppConstants.maxFirestoreMediaBase64Chars) {
        throw const AppException(
          'Esse vídeo ficou pesado demais (máx. 3,5 MB). Corte um trecho menor.',
        );
      }

      if (_isCanceled(current.chatId, current.id)) return;

      final cachedFile =
          await ref.read(mediaCacheServiceProvider).seedChatMediaBytes(
                chatId: current.chatId,
                mediaId: current.id,
                mimeType: 'video/mp4',
                bytes: bytes,
              );

      current = current.copyWith(
        localMediaPath: cachedFile.path,
        sizeBytes: bytes.length,
        progress: 0.72,
      );
      _upsertItem(current);

      await ref.read(chatsRepositoryProvider).sendMediaMessage(
            chatId: current.chatId,
            messageId: current.id,
            sender: current.sender,
            recipient: current.recipient,
            type: MessageTypes.video,
            text: current.text,
            mediaId: current.id,
            mediaDataBase64: b64,
            durationMs: current.durationMs,
            sizeBytes: bytes.length,
            mimeType: 'video/mp4',
            clientCreatedAt: current.clientCreatedAt,
            knownChatExists: current.chatExists,
            replyTo: current.replyTo,
            isForwarded: current.isForwarded,
            isViewOnce: current.isViewOnce,
          );

      _removeItem(current.chatId, current.id);
    } catch (error) {
      if (_isCanceled(current.chatId, current.id)) return;
      final mapped = FirebaseErrorMapper.map(error);
      final latest = _findItem(current.chatId, current.id) ?? current;
      _upsertItem(
        latest.copyWith(
          isFailed: true,
          errorMessage: mapped.message,
        ),
      );
    }
  }

  PendingMediaItem? _findItem(String chatId, String id) {
    final list = state[chatId];
    if (list == null) return null;
    for (final item in list) {
      if (item.id == id) return item;
    }
    return null;
  }

  bool _isCanceled(String chatId, String id) {
    final item = _findItem(chatId, id);
    return item == null || item.isCanceled;
  }

  void _upsertItem(PendingMediaItem item) {
    if (!ref.mounted) return;
    final currentList = List<PendingMediaItem>.from(state[item.chatId] ?? []);
    final idx = currentList.indexWhere((e) => e.id == item.id);
    if (idx >= 0) {
      currentList[idx] = item;
    } else {
      currentList.insert(0, item);
    }
    state = {
      ...state,
      item.chatId: currentList,
    };
    _schedulePersist();
  }

  void _removeItem(String chatId, String id) {
    if (!ref.mounted) return;
    final currentList = List<PendingMediaItem>.from(state[chatId] ?? []);
    currentList.removeWhere((e) => e.id == id);
    final nextMap = Map<String, List<PendingMediaItem>>.from(state);
    if (currentList.isEmpty) {
      nextMap.remove(chatId);
    } else {
      nextMap[chatId] = currentList;
    }
    state = nextMap;
    _schedulePersist();
  }
}

final mediaUploadManagerProvider =
    NotifierProvider<MediaUploadManager, Map<String, List<PendingMediaItem>>>(
  MediaUploadManager.new,
);
