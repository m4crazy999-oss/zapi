import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/services/audio_playback_service.dart';
import '../../../../core/services/chat_preferences_service.dart';
import '../../../../core/services/media_cache_service.dart';
import '../../../../core/services/native_media_bridge.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/services/presence_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/utils/app_exceptions.dart';
import '../../../../core/utils/chat_id_helper.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/utils/zapi_toast.dart';
import '../../../../core/widgets/chat_wallpaper.dart';
import '../../../../core/widgets/zapi_camera_screen.dart';
import '../../../../core/widgets/zapi_mascot.dart';
import '../../../../core/widgets/zapi_photo_editor_screen.dart';
import '../../../../core/widgets/zapi_video_trimmer_screen.dart';
import '../../../auth/domain/app_user.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../contacts/presentation/providers/contacts_providers.dart';
import '../../../profile/presentation/providers/profile_providers.dart';
import '../../../stickers/domain/zapi_sticker.dart';
import '../../../stickers/presentation/providers/stickers_providers.dart';
import '../../data/chats_repository.dart';
import '../../data/media_upload_manager.dart';
import '../../domain/chat_message.dart';
import '../../domain/chat_thread.dart';
import '../providers/chats_providers.dart';
import '../widgets/chat_app_bar.dart';
import '../widgets/chat_audio_mini_bar.dart';
import '../widgets/chat_composer_bar.dart';
import '../widgets/chat_forward_sheet.dart';
import '../widgets/chat_message_actions_sheet.dart';
import '../widgets/chat_pinned_banner.dart';
import '../widgets/chat_poll_sheet.dart';
import '../widgets/chat_slash_commands_bar.dart';
import '../widgets/message_bubble.dart';
import '../widgets/view_once_bubble_content.dart';
import '../widgets/voice_recorder_bar.dart';
import 'fullscreen_image_viewer.dart';
import 'fullscreen_video_viewer.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({
    super.key,
    required this.chatId,
    this.initialReply,
  });

  final String chatId;
  final ReplyQuote? initialReply;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen>
    with WidgetsBindingObserver {
  final _textController = TextEditingController();
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();

  int _messageLimit = AppConstants.messagesPageSize;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  bool _isAtBottom = true;
  bool _hasNewBelow = false;
  bool _isSending = false;
  bool _isCurrentlyTyping = false;
  bool _hasTextInput = false;
  bool _showStickerTray = false;
  bool _isSearching = false;
  bool _isViewOnceMode = false;
  bool _draftLoaded = false;
  String _searchQuery = '';
  int _searchMatchIndex = 0;
  int _lastVisibleCount = 0;
  String? _lastMarkedReadMsgId;
  String? _slashQuery;

  Timer? _typingTimer;
  Timer? _draftTimer;
  ReplyQuote? _replyingTo;
  final Set<String> _pendingHideMessageIds = {};
  final Map<String, Timer> _pendingHideTimers = {};
  final Map<String, GlobalKey> _messageKeys = {};
  final Set<String> _initialMessageIds = {};
  bool _initialMessagesCaptured = false;
  final List<DateTime> _recentSendTimes = [];
  late final NotificationService _notificationService;
  late final ChatsRepository _chatsRepository;
  late final ChatPreferencesNotifier _prefsNotifier;
  late final AudioPlaybackController _audioController;
  late final VoiceRecorderController _voiceController;

  String get _myUid => ref.read(firebaseAuthProvider).currentUser?.uid ?? '';

  String get _peerUid {
    if (_myUid.isEmpty) return '';
    final parts = widget.chatId.split('_');
    if (parts.length == 2) {
      return parts[0] == _myUid ? parts[1] : parts[0];
    }
    return '';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _notificationService = ref.read(notificationServiceProvider);
    _chatsRepository = ref.read(chatsRepositoryProvider);
    _prefsNotifier = ref.read(chatPreferencesProvider.notifier);
    _audioController = ref.read(audioPlaybackProvider.notifier);
    _notificationService.setActiveChatId(widget.chatId);
    _scrollController.addListener(_onScroll);

    _applyInitialDraft(ref.read(chatPreferencesProvider));

    _replyingTo = widget.initialReply;
    _voiceController = VoiceRecorderController(
      onStateChanged: () {
        if (mounted) setState(() {});
      },
      onFeedbackMessage: (msg) {
        if (!mounted) return;
        ZapiToast.showError(context, msg, bottomOffset: 80);
      },
      onBeforeRecordStart: () => _audioController.deactivateForRecording(),
      onCompleted: _handleRecordedVoice,
    );
  }

  void _applyInitialDraft(ChatPreferencesState prefs, {bool notify = false}) {
    if (_draftLoaded || !prefs.isLoaded) return;
    _draftLoaded = true;
    final savedDraft = prefs.draftFor(widget.chatId);
    if (savedDraft.isNotEmpty && _textController.text.isEmpty) {
      _textController.text = savedDraft;
      _textController.selection =
          TextSelection.collapsed(offset: savedDraft.length);
      if (notify) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            setState(() => _hasTextInput = true);
          }
        });
      } else {
        _hasTextInput = true;
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _typingTimer?.cancel();
    _draftTimer?.cancel();
    unawaited(_prefsNotifier.setChatDraft(widget.chatId, _textController.text));
    for (final entry in _pendingHideTimers.entries) {
      entry.value.cancel();
      if (_myUid.isNotEmpty) {
        unawaited(
          _chatsRepository.deleteMessageForMe(
            chatId: widget.chatId,
            messageId: entry.key,
            uid: _myUid,
          ),
        );
      }
    }
    _pendingHideTimers.clear();
    if (_isCurrentlyTyping && _myUid.isNotEmpty) {
      _chatsRepository.setTyping(
        chatId: widget.chatId,
        uid: _myUid,
        isTyping: false,
      );
    }
    _notificationService.setActiveChatId(null);
    unawaited(_audioController.pause());
    unawaited(_voiceController.dispose());
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _textController.dispose();
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _notificationService.setActiveChatId(widget.chatId);
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _notificationService.setActiveChatId(null);
      _stopTypingNow();
      unawaited(_audioController.pause());
    }
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;

    final nearBottom = position.pixels <= 100;
    if (nearBottom != _isAtBottom) {
      setState(() {
        _isAtBottom = nearBottom;
        if (nearBottom) _hasNewBelow = false;
      });
    }

    if (position.pixels >= position.maxScrollExtent - 180 &&
        !_isLoadingMore &&
        _hasMore) {
      setState(() {
        _isLoadingMore = true;
        _messageLimit += AppConstants.messagesPageSize;
      });
    }
  }

  String? _computeSlashQuery(String value) {
    final trimmedLeft = value.trimLeft();
    if (!trimmedLeft.startsWith('/')) return null;
    if (trimmedLeft.contains(' ') || trimmedLeft.contains('\n')) return null;
    return trimmedLeft;
  }

  void _onTextChanged(String value) {
    final hasText = value.trim().isNotEmpty;
    final nextSlash = _computeSlashQuery(value);
    if (hasText != _hasTextInput || nextSlash != _slashQuery) {
      setState(() {
        _hasTextInput = hasText;
        _slashQuery = nextSlash;
      });
    }

    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 350), () {
      unawaited(_prefsNotifier.setChatDraft(widget.chatId, value));
    });

    if (!hasText) {
      _stopTypingNow();
      return;
    }

    if (!_isCurrentlyTyping && _myUid.isNotEmpty) {
      _isCurrentlyTyping = true;
      ref.read(chatsRepositoryProvider).setTyping(
            chatId: widget.chatId,
            uid: _myUid,
            isTyping: true,
          );
    }

    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(seconds: 4), _stopTypingNow);
  }

  void _stopTypingNow() {
    _typingTimer?.cancel();
    if (_isCurrentlyTyping && _myUid.isNotEmpty) {
      _isCurrentlyTyping = false;
      ref.read(chatsRepositoryProvider).setTyping(
            chatId: widget.chatId,
            uid: _myUid,
            isTyping: false,
          );
    }
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
    );
    if (_hasNewBelow) {
      setState(() => _hasNewBelow = false);
    }
  }

  AppUser _resolveEffectivePeer(AppUser? peerUser, ChatThread? thread) {
    final contact = ref.read(contactsByUidProvider)[_peerUid];
    final profile = thread?.profileFor(_peerUid);
    return peerUser ??
        AppUser(
          uid: _peerUid,
          displayName:
              contact?.displayName ?? profile?.displayName ?? 'Usuário Zapi',
          username: contact?.username ?? profile?.username ?? '',
          about: contact?.about ?? profile?.about ?? '',
          bannerPreset:
              profile?.bannerPreset ?? AppConstants.defaultBannerPreset,
          photoBase64: contact?.photoBase64 ?? profile?.photoBase64,
          photoUrl: contact?.photoUrl ?? profile?.photoUrl,
        );
  }

  AppUser? _resolveCurrentUser(AppUser? loadedProfile) {
    if (loadedProfile != null) return loadedProfile;
    final authUser = ref.read(firebaseAuthProvider).currentUser;
    if (authUser == null) return null;
    final fallbackName = (authUser.displayName ?? '').trim().isNotEmpty
        ? authUser.displayName!.trim()
        : 'Usuário Zapi';
    return AppUser(
      uid: authUser.uid,
      displayName: fallbackName,
      username: '',
      about: AppConstants.defaultAbout,
    );
  }

  void _insertEmoji(String emoji) {
    final text = _textController.text;
    final selection = _textController.selection;
    final start =
        selection.isValid ? selection.start.clamp(0, text.length) : text.length;
    final end =
        selection.isValid ? selection.end.clamp(0, text.length) : text.length;
    final nextText = text.replaceRange(start, end, emoji);
    _textController.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
    _onTextChanged(nextText);
  }

  void _insertComposerText(String text, {int? selectStart, int? selectEnd}) {
    _textController.value = TextEditingValue(
      text: text,
      selection: (selectStart != null && selectEnd != null)
          ? TextSelection(baseOffset: selectStart, extentOffset: selectEnd)
          : TextSelection.collapsed(offset: text.length),
    );
    _onTextChanged(text);
    _focusNode.requestFocus();
  }

  bool _canSendWithoutSpam() {
    final now = DateTime.now();
    _recentSendTimes.removeWhere(
      (t) => now.difference(t) > const Duration(seconds: 4),
    );
    if (_recentSendTimes.length >= 6) {
      ZapiToast.showInfo(
        context,
        'Calma aí, aguarde um instante antes de enviar novamente.',
        bottomOffset: 80,
      );
      return false;
    }
    _recentSendTimes.add(now);
    return true;
  }

  Future<void> _sendMessage({
    required AppUser? currentUser,
    required AppUser? peerUser,
    required ChatThread? thread,
  }) async {
    final text = _textController.text.trim();
    final effectiveSender = _resolveCurrentUser(currentUser);
    if (text.isEmpty || _isSending || effectiveSender == null) return;
    if (!_canSendWithoutSpam()) return;

    final effectivePeer = _resolveEffectivePeer(peerUser, thread);
    final quote = _replyingTo;
    final viewOnce = _isViewOnceMode;
    _draftTimer?.cancel();
    _textController.clear();
    unawaited(_prefsNotifier.setChatDraft(widget.chatId, ''));
    _stopTypingNow();
    setState(() {
      _hasTextInput = false;
      _slashQuery = null;
      _replyingTo = null;
      _isViewOnceMode = false;
      _isSending = true;
    });

    unawaited(HapticFeedback.lightImpact());
    try {
      await ref.read(chatsRepositoryProvider).sendTextMessage(
            chatId: widget.chatId,
            sender: effectiveSender,
            recipient: effectivePeer,
            text: text,
            chatExists: thread != null,
            replyTo: quote,
            isViewOnce: viewOnce,
          );
      _scrollToBottom();
    } on AppException catch (e) {
      if (!mounted) return;
      _textController.text = text;
      _textController.selection = TextSelection.collapsed(offset: text.length);
      unawaited(_prefsNotifier.setChatDraft(widget.chatId, text));
      setState(() {
        _hasTextInput = true;
        _isViewOnceMode = viewOnce;
        if (quote != null) _replyingTo = quote;
      });
      ZapiToast.showError(context, e.message, bottomOffset: 80);
    } catch (_) {
      if (!mounted) return;
      _textController.text = text;
      _textController.selection = TextSelection.collapsed(offset: text.length);
      unawaited(_prefsNotifier.setChatDraft(widget.chatId, text));
      setState(() {
        _hasTextInput = true;
        _isViewOnceMode = viewOnce;
        if (quote != null) _replyingTo = quote;
      });
      ZapiToast.showError(
        context,
        'Não foi possível enviar a mensagem. Tente novamente.',
        bottomOffset: 80,
      );
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  Future<void> _openPollComposer({
    required AppUser? currentUser,
    required AppUser? peerUser,
    required ChatThread? thread,
  }) async {
    final effectiveSender = _resolveCurrentUser(currentUser);
    if (effectiveSender == null) return;
    _focusNode.unfocus();

    final draft = await showChatPollSheet(context);
    if (draft == null || !mounted) return;
    if (!_canSendWithoutSpam()) return;

    final effectivePeer = _resolveEffectivePeer(peerUser, thread);
    final quote = _replyingTo;
    setState(() {
      _replyingTo = null;
      _showStickerTray = false;
      _isViewOnceMode = false;
    });

    try {
      await _chatsRepository.createPollMessage(
        chatId: widget.chatId,
        sender: effectiveSender,
        recipient: effectivePeer,
        question: draft.question,
        options: draft.options,
        allowMultiple: draft.allowMultiple,
        chatExists: thread != null,
        replyTo: quote,
      );
      _scrollToBottom();
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message, bottomOffset: 80);
    }
  }

  void _insertSpoilerInComposer() {
    final text = _textController.text;
    final selection = _textController.selection;
    final start =
        selection.isValid ? selection.start.clamp(0, text.length) : text.length;
    final end =
        selection.isValid ? selection.end.clamp(0, text.length) : text.length;
    final selected = start < end ? text.substring(start, end) : 'spoiler';
    final wrapped = '||$selected||';
    final nextText = text.replaceRange(start, end, wrapped);
    _insertComposerText(
      nextText,
      selectStart: start + 2,
      selectEnd: start + 2 + selected.length,
    );
  }

  void _handleSlashCommand(
    ChatSlashCommand command, {
    required AppUser? currentUser,
    required AppUser? peerUser,
    required ChatThread? thread,
  }) {
    _textController.clear();
    setState(() {
      _hasTextInput = false;
      _slashQuery = null;
    });

    switch (command) {
      case ChatSlashCommand.poll:
        unawaited(
          _openPollComposer(
            currentUser: currentUser,
            peerUser: peerUser,
            thread: thread,
          ),
        );
      case ChatSlashCommand.viewOnce:
        setState(() => _isViewOnceMode = true);
        _focusNode.requestFocus();
      case ChatSlashCommand.spoiler:
        _insertComposerText('||spoiler||', selectStart: 2, selectEnd: 9);
    }
  }

  void _openAttachMenu({
    required AppUser? currentUser,
    required AppUser? peerUser,
    required ChatThread? thread,
  }) {
    _focusNode.unfocus();
    final accentColor = AppColors.accentOf(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                Icons.attach_file_rounded,
                color: accentColor,
              ),
              title: const Text('Enviar arquivo (até 4 MB)'),
              onTap: () {
                Navigator.pop(sheetCtx);
                unawaited(
                  _pickAndSendFile(
                    currentUser: currentUser,
                    peerUser: peerUser,
                    thread: thread,
                  ),
                );
              },
            ),
            ListTile(
              leading: Icon(
                Icons.poll_rounded,
                color: accentColor,
              ),
              title: const Text('Criar enquete'),
              onTap: () {
                Navigator.pop(sheetCtx);
                unawaited(
                  _openPollComposer(
                    currentUser: currentUser,
                    peerUser: peerUser,
                    thread: thread,
                  ),
                );
              },
            ),
            ListTile(
              leading: Icon(
                _isViewOnceMode
                    ? Icons.visibility_rounded
                    : Icons.looks_one_rounded,
                color: accentColor,
              ),
              title: Text(
                _isViewOnceMode
                    ? 'Desativar mensagem secreta (1x)'
                    : 'Mensagem secreta (1x)',
              ),
              subtitle: const Text(
                'Texto, foto, vídeo ou áudio que abre só uma vez',
              ),
              onTap: () {
                Navigator.pop(sheetCtx);
                setState(() => _isViewOnceMode = !_isViewOnceMode);
              },
            ),
            ListTile(
              leading: Icon(
                Icons.blur_on_rounded,
                color: accentColor,
              ),
              title: const Text('Spoiler'),
              subtitle: const Text(
                'Oculta o trecho ||assim|| até tocar na mensagem',
              ),
              onTap: () {
                Navigator.pop(sheetCtx);
                _insertSpoilerInComposer();
              },
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }

  Future<void> _openCameraAndMedia({
    required AppUser? currentUser,
    required AppUser? peerUser,
    required ChatThread? thread,
  }) async {
    final effectiveSender = _resolveCurrentUser(currentUser);
    if (effectiveSender == null) return;
    _focusNode.unfocus();

    final captured = await Navigator.push<ZapiCapturedMedia>(
      context,
      MaterialPageRoute(
        builder: (_) => const ZapiCameraScreen(
          allowVideo: true,
          maxPhotos: 10,
        ),
      ),
    );
    if (captured == null || captured.paths.isEmpty || !mounted) return;

    final effectivePeer = _resolveEffectivePeer(peerUser, thread);

    if (captured.kind == ZapiCapturedMediaKind.photos) {
      final edited =
          await Navigator.push<List<({String sourcePath, String caption})>>(
        context,
        MaterialPageRoute(
          builder: (_) => ZapiPhotoEditorScreen(
            initialPaths: captured.paths,
            recipientName: effectivePeer.displayName,
          ),
        ),
      );
      if (edited == null || edited.isEmpty || !mounted) return;
      if (!_canSendWithoutSpam()) return;

      final quote = _replyingTo;
      final viewOnce = _isViewOnceMode;
      setState(() {
        _replyingTo = null;
        _showStickerTray = false;
        _isViewOnceMode = false;
      });

      await ref.read(mediaUploadManagerProvider.notifier).enqueuePhotos(
            chatId: widget.chatId,
            sender: effectiveSender,
            recipient: effectivePeer,
            photos: edited,
            replyTo: quote,
            isViewOnce: viewOnce,
            chatExists: thread != null,
          );
      _scrollToBottom();
      return;
    }

    if (captured.kind == ZapiCapturedMediaKind.video) {
      final trimmed = await Navigator.push<TrimmedVideoOutput>(
        context,
        MaterialPageRoute(
          builder: (_) => ZapiVideoTrimmerScreen(
            videoPath: captured.paths.first,
            maxBytes: AppConstants.maxChatVideoBytes,
            maxDurationMs: 60000,
            primaryButtonLabel: 'Enviar vídeo',
          ),
        ),
      );
      if (trimmed == null || !mounted) return;
      if (!_canSendWithoutSpam()) return;

      final quote = _replyingTo;
      final viewOnce = _isViewOnceMode;
      setState(() {
        _replyingTo = null;
        _showStickerTray = false;
        _isViewOnceMode = false;
      });

      try {
        await ref.read(mediaUploadManagerProvider.notifier).enqueueVideo(
              chatId: widget.chatId,
              sender: effectiveSender,
              recipient: effectivePeer,
              filePath: trimmed.path,
              durationMs: trimmed.durationMs,
              sizeBytes: trimmed.sizeBytes,
              caption: trimmed.caption,
              replyTo: quote,
              isViewOnce: viewOnce,
              chatExists: thread != null,
            );
        _scrollToBottom();
      } on AppException catch (e) {
        if (!mounted) return;
        ZapiToast.showError(context, e.message, bottomOffset: 80);
      }
    }
  }

  Future<void> _pickAndSendFile({
    required AppUser? currentUser,
    required AppUser? peerUser,
    required ChatThread? thread,
  }) async {
    final effectiveSender = _resolveCurrentUser(currentUser);
    if (effectiveSender == null) return;
    _focusNode.unfocus();

    try {
      final picked = await NativeMediaBridge.pickDocument(
        maxBytes: AppConstants.maxChatFileBytes,
      );
      if (picked == null || !mounted) return;
      if (!_canSendWithoutSpam()) return;

      final effectivePeer = _resolveEffectivePeer(peerUser, thread);
      final quote = _replyingTo;
      final viewOnce = _isViewOnceMode;
      setState(() {
        _replyingTo = null;
        _showStickerTray = false;
        _isViewOnceMode = false;
      });

      await ref.read(mediaUploadManagerProvider.notifier).enqueueFile(
            chatId: widget.chatId,
            sender: effectiveSender,
            recipient: effectivePeer,
            filePath: picked.path,
            fileName: picked.fileName,
            mimeType: picked.mimeType,
            sizeBytes: picked.sizeBytes,
            replyTo: quote,
            isViewOnce: viewOnce,
            chatExists: thread != null,
          );
      _scrollToBottom();
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message, bottomOffset: 80);
    } catch (_) {
      if (!mounted) return;
      ZapiToast.showError(
        context,
        'Não foi possível enviar este arquivo.',
        bottomOffset: 80,
      );
    }
  }

  Future<void> _handleRecordedVoice(String filePath, int durationMs) async {
    if (!_canSendWithoutSpam()) return;
    final currentUser =
        _resolveCurrentUser(ref.read(currentUserProfileProvider).value);
    if (currentUser == null) return;
    final thread = ref.read(chatThreadProvider(widget.chatId)).value;
    final peerUser = ref.read(peerUserProfileProvider(_peerUid)).value;
    final effectivePeer = _resolveEffectivePeer(peerUser, thread);
    final quote = _replyingTo;
    final viewOnce = _isViewOnceMode;

    if (mounted) {
      setState(() {
        _replyingTo = null;
        _isViewOnceMode = false;
      });
    }

    try {
      await ref.read(mediaUploadManagerProvider.notifier).enqueueAudio(
            chatId: widget.chatId,
            sender: currentUser,
            recipient: effectivePeer,
            filePath: filePath,
            durationMs: durationMs,
            replyTo: quote,
            isViewOnce: viewOnce,
            chatExists: thread != null,
          );
      _scrollToBottom();
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message, bottomOffset: 80);
    }
  }

  void _openImageViewer(ChatMessage message, String senderLabel) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FullscreenImageViewer(
          senderName: message.senderId == _myUid ? 'Você' : senderLabel,
          timeLabel:
              '${DateFormatter.formatDaySeparator(message.effectiveTime)} às ${DateFormatter.formatTime(message.effectiveTime)}',
          chatId: message.chatId,
          mediaId: message.mediaId,
          mimeType: message.mimeType,
          thumbnailBase64: message.thumbnailBase64,
          imageUrl: message.mediaUrl,
          localFilePath: message.localMediaPath,
          caption: message.text,
        ),
      ),
    );
  }

  void _openVideoViewer(ChatMessage message, String senderLabel) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FullscreenVideoViewer(
          senderName: message.senderId == _myUid ? 'Você' : senderLabel,
          timeLabel:
              '${DateFormatter.formatDaySeparator(message.effectiveTime)} às ${DateFormatter.formatTime(message.effectiveTime)}',
          chatId: message.chatId,
          mediaId: message.mediaId,
          mimeType: message.mimeType,
          localFilePath: message.localMediaPath,
          caption: message.text,
        ),
      ),
    );
  }

  Future<File?> _resolveMessageFile(ChatMessage message) async {
    if (message.localMediaPath != null &&
        await File(message.localMediaPath!).exists()) {
      return File(message.localMediaPath!);
    }
    if (message.chatId.isEmpty ||
        message.mediaId == null ||
        message.mediaId!.isEmpty) {
      return null;
    }
    return ref.read(mediaCacheServiceProvider).getOrFetchChatMedia(
          chatId: message.chatId,
          mediaId: message.mediaId!,
          mimeType: message.mimeType,
          fileName: message.fileName,
        );
  }

  Future<void> _openViewOnceMessage(
    ChatMessage message,
    String senderLabel,
  ) async {
    if (_myUid.isEmpty || message.senderId == _myUid) return;
    if (message.wasOpenedBy(_myUid)) return;

    Future<void> markOpened() => _chatsRepository.markViewOnceOpened(
          chatId: widget.chatId,
          messageId: message.id,
          uid: _myUid,
        );

    final timeLabel =
        '${DateFormatter.formatDaySeparator(message.effectiveTime)} às ${DateFormatter.formatTime(message.effectiveTime)}';

    if (message.isText) {
      try {
        await markOpened();
      } on AppException catch (e) {
        if (!mounted) return;
        ZapiToast.showError(context, e.message, bottomOffset: 80);
        return;
      }
      if (!mounted) return;
      await showSecretTextViewerDialog(
        context: context,
        senderLabel: senderLabel,
        text: message.text,
      );
    } else if (message.isImage) {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => FullscreenImageViewer(
            senderName: senderLabel,
            timeLabel: timeLabel,
            chatId: message.chatId,
            mediaId: message.mediaId,
            mimeType: message.mimeType,
            caption: message.text,
            isViewOnce: true,
            onViewOnceLoaded: markOpened,
          ),
        ),
      );
    } else if (message.isVideo) {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => FullscreenVideoViewer(
            senderName: senderLabel,
            timeLabel: timeLabel,
            chatId: message.chatId,
            mediaId: message.mediaId,
            mimeType: message.mimeType,
            caption: message.text,
            isViewOnce: true,
            onViewOnceLoaded: markOpened,
          ),
        ),
      );
    } else if (message.isFile) {
      if (message.chatId.isEmpty ||
          message.mediaId == null ||
          message.mediaId!.isEmpty) {
        ZapiToast.showError(
          context,
          'Arquivo secreto indisponível.',
          bottomOffset: 80,
        );
        return;
      }
      try {
        final cache = ref.read(mediaCacheServiceProvider);
        final payload = await cache.fetchChatMediaBytesNoCache(
          chatId: message.chatId,
          mediaId: message.mediaId!,
          mimeType: message.mimeType,
          fileName: message.fileName,
        );
        if (!mounted) return;
        if (payload == null || payload.bytes.isEmpty) {
          ZapiToast.showError(
            context,
            'Arquivo secreto indisponível.',
            bottomOffset: 80,
          );
          return;
        }
        final ephemeral = await cache.createEphemeralTempFile(
          bytes: payload.bytes,
          mimeType: payload.mimeType ?? message.mimeType,
          fileName: payload.fileName ?? message.fileName,
        );
        await markOpened();
        if (!mounted) return;
        final result = await OpenFilex.open(
          ephemeral.path,
          type: payload.mimeType ?? message.mimeType,
        );
        if (mounted && result.type != ResultType.done) {
          ZapiToast.showError(
            context,
            'Nenhum aplicativo encontrado para abrir este arquivo.',
            bottomOffset: 80,
          );
        }
      } on AppException catch (e) {
        if (!mounted) return;
        ZapiToast.showError(context, e.message, bottomOffset: 80);
      } catch (_) {
        if (!mounted) return;
        ZapiToast.showError(
          context,
          'Não foi possível abrir este arquivo secreto.',
          bottomOffset: 80,
        );
      }
    } else if (message.isAudio) {
      if (message.chatId.isEmpty ||
          message.mediaId == null ||
          message.mediaId!.isEmpty) {
        ZapiToast.showError(
          context,
          'Áudio secreto indisponível.',
          bottomOffset: 80,
        );
        return;
      }
      try {
        final cache = ref.read(mediaCacheServiceProvider);
        final payload = await cache.fetchChatMediaBytesNoCache(
          chatId: message.chatId,
          mediaId: message.mediaId!,
          mimeType: message.mimeType ?? 'audio/mp4',
        );
        if (!mounted) return;
        if (payload == null || payload.bytes.isEmpty) {
          ZapiToast.showError(
            context,
            'Áudio secreto indisponível.',
            bottomOffset: 80,
          );
          return;
        }
        final ephemeral = await cache.createEphemeralTempFile(
          bytes: payload.bytes,
          mimeType: payload.mimeType ?? message.mimeType ?? 'audio/mp4',
          fileName: payload.fileName,
        );
        await markOpened();
        if (!mounted) return;
        await _audioController.togglePlay(
          messageId: message.id,
          urlOrPath: ephemeral.path,
          isLocalFile: true,
          chatId: widget.chatId,
          senderName: senderLabel,
          fallbackDuration: message.durationMs != null
              ? Duration(milliseconds: message.durationMs!)
              : null,
        );
      } on AppException catch (e) {
        if (!mounted) return;
        ZapiToast.showError(context, e.message, bottomOffset: 80);
      } catch (_) {
        if (!mounted) return;
        ZapiToast.showError(
          context,
          'Não foi possível reproduzir este áudio secreto.',
          bottomOffset: 80,
        );
      }
    }
  }

  Future<void> _toggleReaction(ChatMessage message, String emoji) async {
    if (_myUid.isEmpty ||
        message.isUploading ||
        message.uploadFailed ||
        message.deletedForEveryone) {
      return;
    }
    unawaited(HapticFeedback.selectionClick());
    try {
      await _chatsRepository.toggleReaction(
        chatId: widget.chatId,
        messageId: message.id,
        uid: _myUid,
        emoji: emoji,
        currentReaction: message.reactionFor(_myUid),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message, bottomOffset: 80);
    }
  }

  Future<void> _openFileMessage(ChatMessage message) async {
    final file = await _resolveMessageFile(message);
    if (!mounted) return;
    if (file == null || !await file.exists()) {
      ZapiToast.showError(context, 'Arquivo indisponível.', bottomOffset: 80);
      return;
    }
    final res = await OpenFilex.open(file.path, type: message.mimeType);
    if (!mounted) return;
    if (res.type != ResultType.done) {
      ZapiToast.showError(
        context,
        'Nenhum aplicativo encontrado para abrir este arquivo.',
        bottomOffset: 80,
      );
    }
  }

  Future<void> _shareFileMessage(ChatMessage message) async {
    final file = await _resolveMessageFile(message);
    if (!mounted) return;
    if (file == null || !await file.exists()) {
      ZapiToast.showError(context, 'Arquivo indisponível.', bottomOffset: 80);
      return;
    }
    await Share.shareXFiles([XFile(file.path)], text: message.fileName ?? 'Arquivo');
  }

  Future<void> _openForwardSheet(ChatMessage sourceMessage) async {
    final sender =
        _resolveCurrentUser(ref.read(currentUserProfileProvider).value);
    if (sender == null || _myUid.isEmpty || sourceMessage.isViewOnce) return;

    final target = await showChatForwardSheet(context: context, myUid: _myUid);
    if (target == null || !mounted) return;

    final targetChatId = ChatIdHelper.buildDirectChatId(_myUid, target.uid);
    final recipient = AppUser(
      uid: target.uid,
      displayName: target.displayName,
      username: target.username,
      about: target.about,
      photoBase64: target.photoBase64,
      photoUrl: target.photoUrl,
    );

    try {
      if (sourceMessage.isPoll) {
        await _chatsRepository.createPollMessage(
          chatId: targetChatId,
          sender: sender,
          recipient: recipient,
          question: sourceMessage.text,
          options: sourceMessage.pollOptions,
          allowMultiple: sourceMessage.pollAllowMultiple,
          chatExists: target.chatExists,
        );
      } else if (sourceMessage.isText) {
        await _chatsRepository.sendTextMessage(
          chatId: targetChatId,
          sender: sender,
          recipient: recipient,
          text: sourceMessage.text,
          chatExists: target.chatExists,
          isForwarded: true,
        );
      } else {
        final file = await _resolveMessageFile(sourceMessage);
        if (!mounted) return;
        if (file == null || !await file.exists()) {
          throw const AppException('Mídia indisponível para encaminhar.');
        }

        final uploadMgr = ref.read(mediaUploadManagerProvider.notifier);
        if (sourceMessage.isImage) {
          await uploadMgr.enqueuePhotos(
            chatId: targetChatId,
            sender: sender,
            recipient: recipient,
            photos: [(sourcePath: file.path, caption: sourceMessage.text)],
            isForwarded: true,
          );
        } else if (sourceMessage.isVideo) {
          await uploadMgr.enqueueVideo(
            chatId: targetChatId,
            sender: sender,
            recipient: recipient,
            filePath: file.path,
            durationMs: sourceMessage.durationMs ?? 0,
            sizeBytes: await file.length(),
            caption: sourceMessage.text,
            isForwarded: true,
          );
        } else if (sourceMessage.isAudio) {
          await uploadMgr.enqueueAudio(
            chatId: targetChatId,
            sender: sender,
            recipient: recipient,
            filePath: file.path,
            durationMs: sourceMessage.durationMs ?? 0,
            isForwarded: true,
          );
        } else if (sourceMessage.isFile) {
          await uploadMgr.enqueueFile(
            chatId: targetChatId,
            sender: sender,
            recipient: recipient,
            filePath: file.path,
            fileName: sourceMessage.fileName ?? 'arquivo',
            mimeType: sourceMessage.mimeType ?? 'application/octet-stream',
            sizeBytes: await file.length(),
            isForwarded: true,
          );
        } else if (sourceMessage.isSticker) {
          final bytes = await file.readAsBytes();
          await uploadMgr.sendSticker(
            chatId: targetChatId,
            sender: sender,
            recipient: recipient,
            sticker: ZapiSticker(
              id: sourceMessage.mediaId ?? '',
              dataBase64: base64Encode(bytes),
              mimeType: sourceMessage.mimeType ?? 'image/webp',
              sizeBytes: bytes.length,
              isFavorite: false,
            ),
            chatExists: target.chatExists,
            isForwarded: true,
          );
        }
      }

      if (!mounted) return;
      if (targetChatId != widget.chatId) {
        context.pushReplacement('/chats/$targetChatId');
      } else {
        _scrollToBottom();
      }
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message, bottomOffset: 80);
    } catch (_) {
      if (!mounted) return;
      ZapiToast.showError(
        context,
        'Não foi possível encaminhar esta mensagem.',
        bottomOffset: 80,
      );
    }
  }

  void _toggleSearch() {
    setState(() {
      _isSearching = !_isSearching;
      _searchMatchIndex = 0;
      if (!_isSearching) {
        _searchController.clear();
        _searchQuery = '';
      }
    });
  }

  void _jumpToMessageId({
    required String messageId,
    required List<ChatMessage> allMessages,
  }) {
    final key = _messageKeys[messageId];
    if (key?.currentContext != null) {
      Scrollable.ensureVisible(
        key!.currentContext!,
        alignment: 0.4,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
      return;
    }

    final idx = allMessages.indexWhere((m) => m.id == messageId);
    if (idx >= 0 && _scrollController.hasClients) {
      final maxExtent = _scrollController.position.maxScrollExtent;
      final estimatedOffset = (idx * 78.0).clamp(0.0, maxExtent);
      _scrollController.jumpTo(estimatedOffset);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _messageKeys[messageId]?.currentContext;
        if (mounted && ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            alignment: 0.4,
            duration: const Duration(milliseconds: 180),
          );
        }
      });
    } else {
      ZapiToast.showInfo(
        context,
        'Role mais para cima para carregar esta mensagem.',
        bottomOffset: 80,
      );
    }
  }

  void _hideMessageOptimistically(String messageId) {
    if (_myUid.isEmpty) return;
    _pendingHideTimers[messageId]?.cancel();
    setState(() => _pendingHideMessageIds.add(messageId));

    final timer = Timer(const Duration(seconds: 3), () async {
      _pendingHideTimers.remove(messageId);
      try {
        await _chatsRepository.deleteMessageForMe(
          chatId: widget.chatId,
          messageId: messageId,
          uid: _myUid,
        );
      } on AppException catch (e) {
        if (!mounted) return;
        setState(() => _pendingHideMessageIds.remove(messageId));
        ZapiToast.showError(context, e.message, bottomOffset: 80);
      }
    });
    _pendingHideTimers[messageId] = timer;

    ZapiToast.showUndo(
      context,
      message: 'Mensagem apagada para você',
      bottomOffset: 80,
      onUndo: () {
        _pendingHideTimers.remove(messageId)?.cancel();
        if (mounted) {
          setState(() => _pendingHideMessageIds.remove(messageId));
        }
      },
    );
  }

  void _showMessageActions({
    required ChatMessage message,
    required String senderLabel,
    required bool isLastMessage,
    required bool isPinned,
  }) {
    final isMine = message.senderId == _myUid;
    showChatMessageActionsSheet(
      context: context,
      message: message,
      myUid: _myUid,
      senderLabel: senderLabel,
      isLastMessage: isLastMessage,
      isPinned: isPinned,
      onRetryUpload: () => ref
          .read(mediaUploadManagerProvider.notifier)
          .retryUpload(widget.chatId, message.id),
      onCancelUpload: () => ref
          .read(mediaUploadManagerProvider.notifier)
          .cancelUpload(widget.chatId, message.id),
      onToggleReaction: (emoji) => unawaited(_toggleReaction(message, emoji)),
      onReply: () {
        setState(() {
          _replyingTo = ReplyQuote(
            messageId: message.id,
            senderId: message.senderId,
            senderName: isMine ? 'Você' : senderLabel,
            text: message.quotePreviewText,
          );
        });
        _focusNode.requestFocus();
      },
      onForward: () => unawaited(_openForwardSheet(message)),
      onTogglePin: () async {
        try {
          if (isPinned) {
            await _chatsRepository.unpinMessage(chatId: widget.chatId);
          } else {
            await _chatsRepository.pinMessage(
              chatId: widget.chatId,
              message: message,
              senderLabel: isMine ? 'Você' : senderLabel,
              pinnedByUid: _myUid,
            );
          }
        } on AppException catch (e) {
          if (!mounted) return;
          ZapiToast.showError(context, e.message, bottomOffset: 80);
        }
      },
      onSaveSticker: () async {
        try {
          await ref.read(stickersRepositoryProvider).saveReceivedSticker(
                uid: _myUid,
                chatId: message.chatId,
                mediaId: message.mediaId,
                mimeType: message.mimeType,
              );
        } on AppException catch (e) {
          if (!mounted) return;
          ZapiToast.showError(context, e.message, bottomOffset: 80);
        }
      },
      onOpenFile: () => unawaited(_openFileMessage(message)),
      onSaveFile: () => unawaited(_shareFileMessage(message)),
      onDeleteForMe: () => _hideMessageOptimistically(message.id),
      onDeleteForEveryone: () async {
        try {
          await ref.read(chatsRepositoryProvider).deleteMessageForEveryone(
                chatId: widget.chatId,
                messageId: message.id,
                isLastMessage: isLastMessage,
                mediaId: message.mediaId,
              );
          if (isPinned) {
            unawaited(_chatsRepository.unpinMessage(chatId: widget.chatId));
          }
        } on AppException catch (e) {
          if (!mounted) return;
          ZapiToast.showError(context, e.message, bottomOffset: 80);
        }
      },
    );
  }

  List<ChatMessage> _mergeMessages(
    List<ChatMessage> firestoreMessages,
    List<PendingMediaItem> pendingItems,
  ) {
    final visibleFirestore = firestoreMessages
        .where(
          (m) => !m.isHiddenFor(_myUid) && !_pendingHideMessageIds.contains(m.id),
        )
        .toList();
    final existingIds = {for (final m in visibleFirestore) m.id};

    final activePending = pendingItems
        .where((p) => !existingIds.contains(p.id))
        .map((p) => p.toOptimisticMessage())
        .toList();

    final merged = [...activePending, ...visibleFirestore];
    merged.sort((a, b) => b.clientCreatedAt.compareTo(a.clientCreatedAt));
    return merged;
  }

  bool _canGroupMessages(ChatMessage older, ChatMessage newer) {
    if (older.senderId != newer.senderId) return false;
    if (older.deletedForEveryone || newer.deletedForEveryone) return false;
    if (older.isSticker || newer.isSticker) return false;
    if (older.isViewOnce || newer.isViewOnce) return false;
    if (!DateFormatter.isSameDay(older.effectiveTime, newer.effectiveTime)) {
      return false;
    }
    return newer.effectiveTime.difference(older.effectiveTime).inMinutes.abs() <=
        3;
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(currentUserProfileProvider).value;
    final thread = ref.watch(chatThreadProvider(widget.chatId)).value;
    final peerUid = _peerUid;
    final peerUser = ref.watch(peerUserProfileProvider(peerUid)).value;
    final savedContact = ref.watch(contactsByUidProvider)[peerUid];
    final presence = ref.watch(userPresenceProvider(peerUid)).value ??
        UserPresence.offline;

    final pendingUploads =
        ref.watch(mediaUploadManagerProvider)[widget.chatId] ?? const [];

    final messagesAsync = ref.watch(
      chatMessagesProvider((chatId: widget.chatId, limit: _messageLimit)),
    );

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryText =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    final peerName = savedContact?.effectiveName ??
        peerUser?.displayName ??
        thread?.profileFor(peerUid)?.displayName ??
        'Conversa';
    final peerPhotoBase64 = peerUser?.photoBase64 ??
        savedContact?.photoBase64 ??
        thread?.profileFor(peerUid)?.photoBase64;
    final peerPhoto = peerUser?.photoUrl ??
        savedContact?.photoUrl ??
        thread?.profileFor(peerUid)?.photoUrl;

    final isPeerTyping = thread?.isTyping(peerUid) ?? false;
    final hideLastSeen = (currentUser?.hideLastSeen ?? false) ||
        (peerUser?.hideLastSeen ?? false);
    final hideReadReceipts = currentUser?.hideReadReceipts ?? false;
    final statusLabel = isPeerTyping
        ? 'digitando...'
        : hideLastSeen
            ? null
            : (presence.online
                ? 'online'
                : DateFormatter.formatLastSeen(
                    presence.lastSeen ?? peerUser?.lastSeen,
                  ));

    final isBlockedByPeer =
        (peerUser?.blockedUids.contains(_myUid) ?? false) ||
            (thread?.isBlockedBy(peerUid) ?? false);
    final isBlockedByMe =
        (currentUser?.blockedUids.contains(peerUid) ?? false) ||
            (thread?.isBlockedBy(_myUid) ?? false);
    final enterToSend =
        ref.watch(chatPreferencesProvider.select((s) => s.enterToSend));
    final isServerConnected =
        ref.watch(serverConnectionProvider).value ?? true;

    ref.listen<ChatPreferencesState>(
      chatPreferencesProvider,
      (_, next) => _applyInitialDraft(next, notify: true),
    );

    ref.listen<AsyncValue<List<ChatMessage>>>(
      chatMessagesProvider((chatId: widget.chatId, limit: _messageLimit)),
      (previous, next) {
        final rawMessages = next.value;
        if (rawMessages == null) return;

        final nextHasMore = rawMessages.length >= _messageLimit;
        if (_isLoadingMore || _hasMore != nextHasMore) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            setState(() {
              _isLoadingMore = false;
              _hasMore = nextHasMore;
            });
          });
        }

        final visible = rawMessages
            .where(
              (m) =>
                  !m.isHiddenFor(_myUid) &&
                  !_pendingHideMessageIds.contains(m.id),
            )
            .toList();

        if (!_initialMessagesCaptured) {
          _initialMessagesCaptured = true;
          for (final m in visible) {
            _initialMessageIds.add(m.id);
          }
        }

        if (visible.length > _lastVisibleCount && _lastVisibleCount > 0) {
          final newest = visible.first;
          if (newest.senderId == _myUid || _isAtBottom) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _scrollToBottom();
            });
          } else {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _hasNewBelow = true);
            });
          }
        }
        _lastVisibleCount = visible.length;

        final latestIncoming = rawMessages
            .where((m) => m.senderId != _myUid && !m.hasPendingWrites)
            .firstOrNull;
        final readToken =
            '${latestIncoming?.id ?? ''}_${thread?.unreadFor(_myUid) ?? 0}_$hideReadReceipts';
        if (_myUid.isNotEmpty && _lastMarkedReadMsgId != readToken) {
          _lastMarkedReadMsgId = readToken;
          ref.read(chatsRepositoryProvider).markChatAsRead(
                chatId: widget.chatId,
                currentUid: _myUid,
                messages: rawMessages,
                thread: thread,
                sendReadReceipt: !hideReadReceipts,
              );
        }
      },
    );

    final cachedMessages = messagesAsync.value;
    final mergedMessages = _mergeMessages(
      cachedMessages ?? const [],
      pendingUploads,
    );
    final trimmedSearch = _searchQuery.trim().toLowerCase();
    final searchMatches = _isSearching && trimmedSearch.isNotEmpty
        ? mergedMessages
            .where(
              (m) =>
                  !m.deletedForEveryone &&
                  !m.isViewOnce &&
                  m.text.toLowerCase().contains(trimmedSearch),
            )
            .toList()
        : const <ChatMessage>[];
    final safeMatchIdx = searchMatches.isEmpty
        ? 0
        : _searchMatchIndex.clamp(0, searchMatches.length - 1);

    final pinnedMessage = thread?.pinnedMessage;

    return PopScope(
      canPop: !_showStickerTray && !_isSearching,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_isSearching) {
          _toggleSearch();
        } else if (_showStickerTray) {
          setState(() => _showStickerTray = false);
        }
      },
      child: Scaffold(
        appBar: ChatAppBar(
          isSearching: _isSearching,
          searchController: _searchController,
          searchQuery: _searchQuery,
          onToggleSearch: _toggleSearch,
          onSearchChanged: (value) => setState(() {
            _searchQuery = value;
            _searchMatchIndex = 0;
          }),
          onClearSearch: () {
            _searchController.clear();
            setState(() {
              _searchQuery = '';
              _searchMatchIndex = 0;
            });
          },
          onOpenProfile: () async {
            final action = await context.push<String>(
              '/chats/${widget.chatId}/profile',
            );
            if (action == 'search' && mounted && !_isSearching) {
              _toggleSearch();
            }
          },
          peerName: peerName,
          peerPhotoBase64: peerPhotoBase64,
          peerPhoto: peerPhoto,
          statusLabel: statusLabel,
          highlightStatus: isPeerTyping || presence.online,
        ),
        body: Column(
          children: [
            if (_isSearching && trimmedSearch.isNotEmpty)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
                child: Row(
                  children: [
                    Text(
                      searchMatches.isEmpty
                          ? 'Nenhuma mensagem encontrada'
                          : '${safeMatchIdx + 1} de ${searchMatches.length}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: secondaryText,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Ocorrência anterior',
                      visualDensity: VisualDensity.compact,
                      onPressed: searchMatches.isNotEmpty &&
                              safeMatchIdx + 1 < searchMatches.length
                          ? () {
                              final nextIdx = safeMatchIdx + 1;
                              setState(() => _searchMatchIndex = nextIdx);
                              _jumpToMessageId(
                                messageId: searchMatches[nextIdx].id,
                                allMessages: mergedMessages,
                              );
                            }
                          : null,
                      icon: const Icon(Icons.keyboard_arrow_up_rounded),
                    ),
                    IconButton(
                      tooltip: 'Próxima ocorrência',
                      visualDensity: VisualDensity.compact,
                      onPressed: searchMatches.isNotEmpty && safeMatchIdx > 0
                          ? () {
                              final nextIdx = safeMatchIdx - 1;
                              setState(() => _searchMatchIndex = nextIdx);
                              _jumpToMessageId(
                                messageId: searchMatches[nextIdx].id,
                                allMessages: mergedMessages,
                              );
                            }
                          : null,
                      icon: const Icon(Icons.keyboard_arrow_down_rounded),
                    ),
                  ],
                ),
              ),
            if (pinnedMessage != null && !_isSearching)
              ChatPinnedBanner(
                pinned: pinnedMessage,
                onTap: () => _jumpToMessageId(
                  messageId: pinnedMessage.messageId,
                  allMessages: mergedMessages,
                ),
                onUnpin: () async {
                  try {
                    await _chatsRepository.unpinMessage(chatId: widget.chatId);
                  } on AppException catch (e) {
                    if (!context.mounted) return;
                    ZapiToast.showError(context, e.message, bottomOffset: 80);
                  }
                },
              ),
            ChatAudioMiniBar(chatId: widget.chatId),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: isServerConnected
                  ? const SizedBox.shrink()
                  : Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.8,
                              color: Color(0xFFD97706),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Sem conexão — envios entram na fila automática',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? const Color(0xFFFBBF24)
                                    : const Color(0xFFB45309),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
            Expanded(
              child: ChatWallpaperBackground(
                preset: ref.watch(chatWallpaperProvider),
                child: Stack(
                  children: [
                    if (cachedMessages == null && messagesAsync.isLoading)
                      const Center(child: CircularProgressIndicator())
                    else if (cachedMessages == null && messagesAsync.hasError)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: ZapiMascotWithBubble(
                            mood: ZapiMascotMood.waiting,
                            mascotSize: 92,
                            message:
                                'Ops! Não consegui carregar as mensagens agora. Verifique sua conexão.',
                          ),
                        ),
                      )
                    else if (mergedMessages.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: ZapiMascotWithBubble(
                            mood: ZapiMascotMood.happy,
                            mascotSize: 96,
                            message:
                                'Oi! Mande um olá, áudio, foto, enquete ou figurinha para $peerName.',
                          ),
                        ),
                      )
                    else
                      ListView.builder(
                        controller: _scrollController,
                        reverse: true,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        itemCount:
                            mergedMessages.length + (_isLoadingMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (_isLoadingMore &&
                              index == mergedMessages.length) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: Center(
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              ),
                            );
                          }

                          final message = mergedMessages[index];
                          final messageKey = _messageKeys.putIfAbsent(
                            message.id,
                            () => GlobalKey(),
                          );
                          final olderMessage = index + 1 < mergedMessages.length
                              ? mergedMessages[index + 1]
                              : null;
                          final newerMessage =
                              index > 0 ? mergedMessages[index - 1] : null;
                          final showDateChip = olderMessage == null ||
                              !DateFormatter.isSameDay(
                                message.effectiveTime,
                                olderMessage.effectiveTime,
                              );
                          final isFirstInGroup = olderMessage == null ||
                              !_canGroupMessages(olderMessage, message);
                          final isLastInGroup = newerMessage == null ||
                              !_canGroupMessages(message, newerMessage);
                          final sameMinuteAsNewer = newerMessage != null &&
                              !isLastInGroup &&
                              DateFormatter.formatTime(message.effectiveTime) ==
                                  DateFormatter.formatTime(
                                    newerMessage.effectiveTime,
                                  );
                          final showTimestamp = isLastInGroup ||
                              !sameMinuteAsNewer ||
                              message.isUploading ||
                              message.uploadFailed ||
                              message.deletedForEveryone ||
                              message.isViewOnce;
                          final animateEntrance = _initialMessagesCaptured &&
                              !_initialMessageIds.contains(message.id);

                          final isLastMessage =
                              thread?.lastMessageId == message.id;
                          final isPinned =
                              pinnedMessage?.messageId == message.id;

                          return Column(
                            key: messageKey,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (showDateChip)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: AppSpacing.md,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.md,
                                      vertical: AppSpacing.xs,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.surface(context),
                                      borderRadius: BorderRadius.circular(
                                        AppRadii.field,
                                      ),
                                      border: Border.all(
                                        color: AppColors.border(context),
                                      ),
                                    ),
                                    child: Text(
                                      DateFormatter.formatDaySeparator(
                                        message.effectiveTime,
                                      ),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: secondaryText,
                                      ),
                                    ),
                                  ),
                                ),
                              MessageBubble(
                                message: message,
                                isMine: message.senderId == _myUid,
                                currentUid: _myUid,
                                peerUid: peerUid,
                                senderLabel: peerName,
                                highlightQuery:
                                    _isSearching ? _searchQuery : '',
                                hideReadReceipts: hideReadReceipts,
                                isFirstInGroup: isFirstInGroup,
                                isLastInGroup: isLastInGroup,
                                showTimestamp: showTimestamp,
                                animateEntrance: animateEntrance,
                                onReactionTap: (emoji) =>
                                    _toggleReaction(message, emoji),
                                onPollVote: (optIndex) async {
                                  unawaited(HapticFeedback.selectionClick());
                                  try {
                                    await _chatsRepository.votePoll(
                                      chatId: widget.chatId,
                                      messageId: message.id,
                                      uid: _myUid,
                                      optionIndex: optIndex,
                                      currentUserPicks:
                                          message.pollVotes[_myUid] ?? const [],
                                      allowMultiple: message.pollAllowMultiple,
                                    );
                                  } on AppException catch (e) {
                                    if (!context.mounted) return;
                                    ZapiToast.showError(
                                      context,
                                      e.message,
                                      bottomOffset: 80,
                                    );
                                  }
                                },
                                onViewOnceTap: () => unawaited(
                                  _openViewOnceMessage(message, peerName),
                                ),
                                onLongPress: () => _showMessageActions(
                                  message: message,
                                  senderLabel: peerName,
                                  isLastMessage: isLastMessage,
                                  isPinned: isPinned,
                                ),
                                onImageTap: () =>
                                    _openImageViewer(message, peerName),
                                onVideoTap: () =>
                                    _openVideoViewer(message, peerName),
                                onCancelUpload: message.isUploading ||
                                        message.uploadFailed
                                    ? () => ref
                                        .read(
                                          mediaUploadManagerProvider.notifier,
                                        )
                                        .cancelUpload(widget.chatId, message.id)
                                    : null,
                                onRetryUpload: message.uploadFailed
                                    ? () => ref
                                        .read(
                                          mediaUploadManagerProvider.notifier,
                                        )
                                        .retryUpload(widget.chatId, message.id)
                                    : null,
                                onAudioStarted: () {
                                  if (message.senderId != _myUid &&
                                      !message.wasPlayedBy(_myUid)) {
                                    ref
                                        .read(chatsRepositoryProvider)
                                        .markAudioPlayed(
                                          chatId: widget.chatId,
                                          messageId: message.id,
                                          currentUid: _myUid,
                                        );
                                  }
                                },
                              ),
                            ],
                          );
                        },
                      ),
                    if (!_isAtBottom || _hasNewBelow)
                      Positioned(
                        right: AppSpacing.lg,
                        bottom: AppSpacing.md,
                        child: FloatingActionButton.small(
                          tooltip: 'Ir para a última mensagem',
                          elevation: 0,
                          highlightElevation: 0,
                          shape: CircleBorder(
                            side: BorderSide(color: AppColors.border(context)),
                          ),
                          onPressed: _scrollToBottom,
                          backgroundColor: AppColors.surface(context),
                          foregroundColor: AppColors.textPrimary(context),
                          child: Stack(
                            clipBehavior: Clip.none,
                            alignment: Alignment.center,
                            children: [
                              const Icon(Icons.keyboard_arrow_down_rounded),
                              if (_hasNewBelow)
                                Positioned(
                                  right: -4,
                                  top: -4,
                                  child: Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: AppColors.accentOf(context),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (isBlockedByPeer || isBlockedByMe)
              SafeArea(
                top: false,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          isBlockedByMe
                              ? 'Você bloqueou este contato.'
                              : 'Você não pode enviar mensagens para esta conversa.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: secondaryText, fontSize: 13.5),
                        ),
                      ),
                      if (isBlockedByMe) ...[
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () =>
                              context.push('/chats/${widget.chatId}/profile'),
                          child: const Text('Desbloquear'),
                        ),
                      ],
                    ],
                  ),
                ),
              )
            else
              ChatComposerBar(
                textController: _textController,
                focusNode: _focusNode,
                voiceController: _voiceController,
                hasTextInput: _hasTextInput,
                isSending: _isSending,
                enterToSend: enterToSend,
                showStickerTray: _showStickerTray,
                isViewOnceMode: _isViewOnceMode,
                slashQuery: _slashQuery,
                replyingTo: _replyingTo,
                onCancelReply: () => setState(() => _replyingTo = null),
                onCancelViewOnce: () => setState(() => _isViewOnceMode = false),
                onSlashCommandSelected: (cmd) => _handleSlashCommand(
                  cmd,
                  currentUser: currentUser,
                  peerUser: peerUser,
                  thread: thread,
                ),
                onTextChanged: _onTextChanged,
                onSendText: () => unawaited(
                  _sendMessage(
                    currentUser: currentUser,
                    peerUser: peerUser,
                    thread: thread,
                  ),
                ),
                onToggleStickerTray: () {
                  if (_showStickerTray) {
                    setState(() => _showStickerTray = false);
                    _focusNode.requestFocus();
                  } else {
                    _focusNode.unfocus();
                    setState(() => _showStickerTray = true);
                  }
                },
                onFieldTap: () {
                  if (_showStickerTray) {
                    setState(() => _showStickerTray = false);
                  }
                },
                onOpenAttachMenu: () => _openAttachMenu(
                  currentUser: currentUser,
                  peerUser: peerUser,
                  thread: thread,
                ),
                onOpenCamera: () => unawaited(
                  _openCameraAndMedia(
                    currentUser: currentUser,
                    peerUser: peerUser,
                    thread: thread,
                  ),
                ),
                onEmojiSelected: _insertEmoji,
                onStickerSelected: (sticker) async {
                  if (!_canSendWithoutSpam()) return;
                  final effectiveSender = _resolveCurrentUser(currentUser);
                  if (effectiveSender == null) return;
                  final effectivePeer = _resolveEffectivePeer(peerUser, thread);
                  final quote = _replyingTo;
                  if (_replyingTo != null) {
                    setState(() => _replyingTo = null);
                  }
                  try {
                    await ref
                        .read(mediaUploadManagerProvider.notifier)
                        .sendSticker(
                          chatId: widget.chatId,
                          sender: effectiveSender,
                          recipient: effectivePeer,
                          sticker: sticker,
                          chatExists: thread != null,
                          replyTo: quote,
                        );
                    _scrollToBottom();
                  } on AppException catch (e) {
                    if (!mounted) return;
                    ZapiToast.showError(context, e.message, bottomOffset: 80);
                  }
                },
              ),
          ],
        ),
      ),
    );
  }
}
