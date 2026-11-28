import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/services/chat_preferences_service.dart';
import '../../../../core/services/presence_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/chat_id_helper.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/utils/zapi_toast.dart';
import '../../../../core/widgets/shimmer_skeleton.dart';
import '../../../../core/widgets/zapi_avatar.dart';
import '../../../../core/widgets/zapi_mascot.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../contacts/domain/app_contact.dart';
import '../../../contacts/presentation/providers/contacts_providers.dart';
import '../../../profile/presentation/providers/profile_providers.dart';
import '../../data/media_upload_manager.dart';
import '../../domain/chat_message.dart';
import '../../domain/chat_thread.dart';
import '../providers/chats_providers.dart';
import '../widgets/message_bubble.dart';

class ChatsListScreen extends ConsumerStatefulWidget {
  const ChatsListScreen({super.key});

  @override
  ConsumerState<ChatsListScreen> createState() => _ChatsListScreenState();
}

class _ChatsListScreenState extends ConsumerState<ChatsListScreen> {
  final _searchController = TextEditingController();
  bool _isSearching = false;
  bool _showArchivedOnly = false;
  bool _playedEntrance = false;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_playedEntrance) {
        setState(() => _playedEntrance = true);
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  MessageStatus _parseThreadStatus(
    ChatThread thread, {
    required bool hideReadReceipts,
  }) {
    if (thread.hasPendingWrites) return MessageStatus.sending;
    switch (thread.lastMessageStatus) {
      case 'read':
        return hideReadReceipts
            ? MessageStatus.delivered
            : MessageStatus.read;
      case 'delivered':
        return MessageStatus.delivered;
      default:
        return MessageStatus.sent;
    }
  }

  void _showChatActionsSheet(
    ChatThread chat,
    String displayName,
  ) {
    final prefs = ref.read(chatPreferencesProvider);
    final isPinned = prefs.isPinned(chat.chatId);
    final isMuted = prefs.isMuted(chat.chatId);
    final isArchived = prefs.isArchived(chat.chatId);

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xs,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                child: Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  isPinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
                ),
                title: Text(
                  isPinned ? 'Desafixar do topo' : 'Fixar no topo',
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  ref
                      .read(chatPreferencesProvider.notifier)
                      .setChatPinned(chat.chatId, !isPinned);
                },
              ),
              ListTile(
                leading: Icon(
                  isMuted
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_off_rounded,
                ),
                title: Text(
                  isMuted ? 'Reativar notificações' : 'Silenciar conversa',
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  ref
                      .read(chatPreferencesProvider.notifier)
                      .setChatMuted(chat.chatId, !isMuted);
                },
              ),
              ListTile(
                leading: Icon(
                  isArchived
                      ? Icons.unarchive_rounded
                      : Icons.archive_rounded,
                ),
                title: Text(
                  isArchived ? 'Desarquivar conversa' : 'Arquivar conversa',
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  ref
                      .read(chatPreferencesProvider.notifier)
                      .setChatArchived(chat.chatId, !isArchived);
                },
              ),
              ListTile(
                leading: const Icon(Icons.person_rounded),
                title: const Text('Ver perfil'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  context.push('/chats/${chat.chatId}/profile');
                },
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ),
        );
      },
    );
  }

  IconData? _mediaPreviewIcon(ChatThread thread) {
    switch (thread.lastMessageType) {
      case MessageTypes.image:
        return Icons.photo_camera_rounded;
      case MessageTypes.video:
        return Icons.videocam_rounded;
      case MessageTypes.file:
        return Icons.insert_drive_file_rounded;
      case MessageTypes.audio:
        return Icons.mic_rounded;
      case MessageTypes.sticker:
        return Icons.sticky_note_2_rounded;
      case MessageTypes.text:
        return null;
      default:
        final trimmed = thread.lastMessage.trim();
        if (trimmed.startsWith('\u{1F4F7}') ||
            trimmed == 'Foto' ||
            trimmed.startsWith('Foto:')) {
          return Icons.photo_camera_rounded;
        }
        if (trimmed == 'Vídeo' || trimmed.startsWith('Vídeo')) {
          return Icons.videocam_rounded;
        }
        if (trimmed == 'Arquivo' || trimmed.startsWith('Arquivo:')) {
          return Icons.insert_drive_file_rounded;
        }
        if (trimmed.startsWith('\u{1F3A4}') || trimmed.startsWith('Áudio ')) {
          return Icons.mic_rounded;
        }
        if (trimmed == 'Figurinha') {
          return Icons.sticky_note_2_rounded;
        }
        return null;
    }
  }

  String _cleanLastMessageLabel(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('\u{1F4F7} ')) return trimmed.substring(2).trimLeft();
    if (trimmed.startsWith('\u{1F3A4} ')) return trimmed.substring(2).trimLeft();
    return raw;
  }

  void _toggleSearch() {
    setState(() {
      _isSearching = !_isSearching;
      if (!_isSearching) {
        _searchController.clear();
        _searchQuery = '';
      }
    });
  }

  void _openNewChatSheet(String myUid) {
    if (myUid.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return Consumer(
          builder: (context, ref, _) {
            final contactsAsync = ref.watch(contactsListProvider);
            final secondaryText = AppColors.textSecondary(context);

            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.68,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.xs,
                        AppSpacing.lg,
                        AppSpacing.md,
                      ),
                      child: Text(
                        'Nova conversa',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 18,
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    Flexible(
                      child: contactsAsync.when(
                        loading: () => const Padding(
                          padding: EdgeInsets.all(AppSpacing.xl),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                        error: (_, __) => Padding(
                          padding: const EdgeInsets.all(AppSpacing.xl),
                          child: Text(
                            'Não foi possível carregar seus contatos.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: secondaryText),
                          ),
                        ),
                        data: (contacts) {
                          if (contacts.isEmpty) {
                            return Padding(
                              padding: const EdgeInsets.all(AppSpacing.xl),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const ZapiMascot(
                                    mood: ZapiMascotMood.waiting,
                                    size: 88,
                                  ),
                                  const SizedBox(height: AppSpacing.md),
                                  const Text(
                                    'Você ainda não adicionou contatos.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 16,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Text(
                                    'Adicione alguém na aba Contatos para iniciar uma conversa.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: secondaryText,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.lg),
                                  FilledButton.icon(
                                    onPressed: () {
                                      Navigator.pop(sheetCtx);
                                      context.go('/contacts');
                                    },
                                    icon: const Icon(Icons.people_rounded),
                                    label: const Text('Ir para Contatos'),
                                  ),
                                ],
                              ),
                            );
                          }

                          return ListView.separated(
                            shrinkWrap: true,
                            itemCount: contacts.length,
                            separatorBuilder: (_, __) => const Divider(
                              indent: 76,
                              height: 1,
                            ),
                            itemBuilder: (context, index) {
                              final contact = contacts[index];
                              return ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.lg,
                                  vertical: AppSpacing.xs,
                                ),
                                leading: ZapiAvatar(
                                  displayName: contact.effectiveName,
                                  photoBase64: contact.photoBase64,
                                  photoUrl: contact.photoUrl,
                                  radius: 22,
                                ),
                                title: Text(
                                  contact.effectiveName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 16,
                                  ),
                                ),
                                subtitle: Text(
                                  contact.about.trim().isNotEmpty
                                      ? contact.about
                                      : '@${contact.username}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: secondaryText,
                                    fontSize: 12,
                                  ),
                                ),
                                onTap: () {
                                  Navigator.pop(sheetCtx);
                                  final chatId = ChatIdHelper.buildDirectChatId(
                                    myUid,
                                    contact.contactUid,
                                  );
                                  context.push('/chats/$chatId');
                                },
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildChatRow({
    required BuildContext context,
    required ChatThread chat,
    required String myUid,
    required Map<String, AppContact> contactsByUid,
    required ChatPreferencesState prefs,
    required List<PendingMediaItem> pendingUploads,
    required bool hideReadReceipts,
    required Color secondaryText,
    required Color accentColor,
  }) {
    final otherUid = chat.otherParticipantUid(myUid);
    final savedContact = contactsByUid[otherUid];
    final threadProfile = chat.profileFor(otherUid);

    final displayName = savedContact?.effectiveName ??
        threadProfile?.displayName ??
        'Contato Zapi';
    final photoBase64 = savedContact?.photoBase64 ?? threadProfile?.photoBase64;
    final photoUrl = savedContact?.photoUrl ?? threadProfile?.photoUrl;
    final unread = chat.unreadFor(myUid);
    final isTyping = chat.isTyping(otherUid);
    final sentByMe = chat.lastMessageSenderId == myUid;
    final isPinned = prefs.isPinned(chat.chatId);
    final isMuted = prefs.isMuted(chat.chatId);
    final isArchived = prefs.isArchived(chat.chatId);
    final draft = prefs.draftFor(chat.chatId);
    final hasFailedUpload = pendingUploads.any((p) => p.isFailed);
    final hasActiveUpload =
        !hasFailedUpload && pendingUploads.any((p) => !p.isFailed);

    final rowContent = ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      leading: ZapiAvatar(
        displayName: displayName,
        photoBase64: photoBase64,
        photoUrl: photoUrl,
        radius: 26,
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 16,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            DateFormatter.formatChatListTimestamp(chat.lastMessageAt),
            style: TextStyle(
              fontSize: 12,
              fontWeight: unread > 0 ? FontWeight.w600 : FontWeight.w400,
              color: unread > 0 ? accentColor : secondaryText,
            ),
          ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: Row(
          children: [
            if (!isTyping &&
                draft.isEmpty &&
                !hasFailedUpload &&
                !hasActiveUpload &&
                sentByMe) ...[
              MessageStatusIcon(
                status: _parseThreadStatus(
                  chat,
                  hideReadReceipts: hideReadReceipts,
                ),
                size: 16,
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
            if (!isTyping &&
                draft.isEmpty &&
                !hasFailedUpload &&
                !hasActiveUpload) ...[
              Builder(
                builder: (context) {
                  final icon = _mediaPreviewIcon(chat);
                  if (icon == null) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: Icon(
                      icon,
                      size: 15,
                      color: secondaryText,
                    ),
                  );
                },
              ),
            ],
            if (!isTyping && hasFailedUpload) ...[
              Icon(
                Icons.error_outline_rounded,
                size: 15,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(width: AppSpacing.xs),
            ] else if (!isTyping && hasActiveUpload) ...[
              Icon(
                Icons.cloud_upload_outlined,
                size: 15,
                color: AppColors.emerald,
              ),
              const SizedBox(width: AppSpacing.xs),
            ],
            Expanded(
              child: isTyping
                  ? const Text(
                      'digitando...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.emerald,
                      ),
                    )
                  : hasFailedUpload
                      ? Text(
                          'Falha ao enviar mídia',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.error,
                          ),
                        )
                      : hasActiveUpload
                          ? const Text(
                              'Enviando mídia...',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.emerald,
                              ),
                            )
                          : draft.isNotEmpty
                              ? Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: 'Rascunho: ',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .error,
                                        ),
                                      ),
                                      TextSpan(
                                        text: draft.replaceAll('\n', ' '),
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: secondaryText,
                                        ),
                                      ),
                                    ],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                )
                              : Text(
                                  _cleanLastMessageLabel(chat.lastMessage),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: secondaryText,
                                  ),
                                ),
            ),
            if (isMuted) ...[
              const SizedBox(width: AppSpacing.xs),
              Icon(
                Icons.notifications_off_rounded,
                size: 15,
                color: secondaryText,
              ),
            ],
            if (isPinned) ...[
              const SizedBox(width: AppSpacing.xs),
              Icon(
                Icons.push_pin_rounded,
                size: 15,
                color: secondaryText,
              ),
            ],
            if (unread > 0) ...[
              const SizedBox(width: AppSpacing.sm),
              Container(
                constraints: const BoxConstraints(minWidth: 22),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: accentColor,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
                alignment: Alignment.center,
                child: Text(
                  unread > 99 ? '99+' : '$unread',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      onTap: () => context.push('/chats/${chat.chatId}'),
      onLongPress: () => _showChatActionsSheet(chat, displayName),
    );

    return Dismissible(
      key: ValueKey('chat_row_${chat.chatId}_$isArchived'),
      direction: _isSearching
          ? DismissDirection.none
          : DismissDirection.horizontal,
      background: Container(
        color: AppColors.surface2(context),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        child: Row(
          children: [
            Icon(
              isArchived ? Icons.unarchive_rounded : Icons.archive_rounded,
              color: AppColors.textPrimary(context),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              isArchived ? 'Desarquivar' : 'Arquivar',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: AppColors.textPrimary(context),
              ),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        color: AppColors.surface2(context),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              isMuted ? 'Reativar som' : 'Silenciar',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: AppColors.textPrimary(context),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Icon(
              isMuted
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_off_rounded,
              color: AppColors.textPrimary(context),
            ),
          ],
        ),
      ),
      confirmDismiss: (direction) async {
        unawaited(HapticFeedback.selectionClick());
        if (direction == DismissDirection.endToStart) {
          await ref
              .read(chatPreferencesProvider.notifier)
              .setChatMuted(chat.chatId, !isMuted);
          if (mounted) {
            ZapiToast.showInfo(
              context,
              !isMuted
                  ? 'Conversa silenciada.'
                  : 'Notificações da conversa reativadas.',
            );
          }
          return false;
        }
        return true;
      },
      onDismissed: (direction) {
        if (direction == DismissDirection.startToEnd) {
          unawaited(
            ref
                .read(chatPreferencesProvider.notifier)
                .setChatArchived(chat.chatId, !isArchived),
          );
          if (mounted) {
            ZapiToast.showUndo(
              context,
              message: !isArchived
                  ? 'Conversa arquivada'
                  : 'Conversa movida para Conversas',
              onUndo: () {
                unawaited(
                  ref
                      .read(chatPreferencesProvider.notifier)
                      .setChatArchived(chat.chatId, isArchived),
                );
              },
            );
          }
        }
      },
      child: rowContent,
    );
  }

  @override
  Widget build(BuildContext context) {
    final myUid =
        ref.watch(authStateProvider.select((s) => s.value?.uid)) ?? '';
    final myUser = ref.watch(currentUserProfileProvider).value;
    final hideReadReceipts = myUser?.hideReadReceipts ?? false;
    final prefs = ref.watch(chatPreferencesProvider);
    final uploadsByChat = ref.watch(mediaUploadManagerProvider);
    final chatsAsync = ref.watch(userChatsProvider);
    final contactsByUid = ref.watch(contactsByUidProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryText = AppColors.textSecondary(context);
    final accentColor = AppColors.accentOf(context);
    final borderColor = AppColors.border(context);

    final isServerConnected =
        ref.watch(serverConnectionProvider).value ?? true;
    final normalizedQuery = _searchQuery.trim().toLowerCase();
    final chats = chatsAsync.value;
    final disableAnims = MediaQuery.disableAnimationsOf(context);

    Widget bodyContent;
    if (chats == null) {
      if (chatsAsync.hasError) {
        bodyContent = Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ZapiMascotWithBubble(
                  mood: ZapiMascotMood.waiting,
                  mascotSize: 88,
                  message: 'Ops! Tive um problema ao carregar suas conversas.',
                ),
                const SizedBox(height: AppSpacing.lg),
                FilledButton.icon(
                  onPressed: () => ref.invalidate(userChatsProvider),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Tentar novamente'),
                ),
              ],
            ),
          ),
        );
      } else {
        bodyContent = const ZapiListSkeleton();
      }
    } else {
      final archivedCount =
          chats.where((c) => prefs.isArchived(c.chatId)).length;

      final scopedChats = normalizedQuery.isNotEmpty
          ? chats.where((chat) {
              final otherUid = chat.otherParticipantUid(myUid);
              final savedContact = contactsByUid[otherUid];
              final threadProfile = chat.profileFor(otherUid);
              final displayName = savedContact?.effectiveName ??
                  threadProfile?.displayName ??
                  '';
              final username =
                  savedContact?.username ?? threadProfile?.username ?? '';
              final about =
                  savedContact?.about ?? threadProfile?.about ?? '';
              final draft = prefs.draftFor(chat.chatId);
              final pendingUploads =
                  uploadsByChat[chat.chatId] ?? const <PendingMediaItem>[];
              return displayName.toLowerCase().contains(normalizedQuery) ||
                  username.toLowerCase().contains(normalizedQuery) ||
                  about.toLowerCase().contains(normalizedQuery) ||
                  chat.lastMessage.toLowerCase().contains(normalizedQuery) ||
                  draft.toLowerCase().contains(normalizedQuery) ||
                  pendingUploads.any(
                    (p) =>
                        p.text.toLowerCase().contains(normalizedQuery) ||
                        (p.fileName ?? '')
                            .toLowerCase()
                            .contains(normalizedQuery),
                  );
            }).toList()
          : chats
              .where(
                (chat) => _showArchivedOnly
                    ? prefs.isArchived(chat.chatId)
                    : !prefs.isArchived(chat.chatId),
              )
              .toList();

      scopedChats.sort((a, b) {
        final aPinned = prefs.isPinned(a.chatId);
        final bPinned = prefs.isPinned(b.chatId);
        if (aPinned != bPinned) return aPinned ? -1 : 1;
        final aTime = a.lastMessageAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bTime = b.lastMessageAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bTime.compareTo(aTime);
      });

      final showArchivedRow =
          !_isSearching && !_showArchivedOnly && archivedCount > 0;

      if (scopedChats.isEmpty && !showArchivedRow) {
        bodyContent = Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ZapiMascotWithBubble(
                  mood: normalizedQuery.isNotEmpty
                      ? ZapiMascotMood.excited
                      : ZapiMascotMood.waiting,
                  mascotSize: 96,
                  message: normalizedQuery.isNotEmpty
                      ? 'Não achei nenhuma conversa com "$normalizedQuery".'
                      : (_showArchivedOnly
                          ? 'Nenhuma conversa arquivada. Deslize um chat para guardar aqui.'
                          : 'Tudo quietinho por aqui! Toque em + para começar uma conversa.'),
                ),
                if (normalizedQuery.isEmpty && !_showArchivedOnly) ...[
                  const SizedBox(height: AppSpacing.lg),
                  FilledButton.icon(
                    onPressed: () => _openNewChatSheet(myUid),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Nova conversa'),
                  ),
                ],
              ],
            ),
          ),
        );
      } else {
        final itemCount = scopedChats.length + (showArchivedRow ? 1 : 0);
        bodyContent = AnimatedOpacity(
          opacity: disableAnims || _playedEntrance ? 1.0 : 0.0,
          duration: disableAnims
              ? Duration.zero
              : const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          child: ListView.separated(
            padding: const EdgeInsets.only(bottom: AppSpacing.xl),
            itemCount: itemCount,
            separatorBuilder: (_, index) => Divider(
              indent: (showArchivedRow && index == 0) ? 0 : 84,
              height: 1,
              thickness: 1,
              color: borderColor,
            ),
            itemBuilder: (context, index) {
              if (showArchivedRow && index == 0) {
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.sm,
                  ),
                  leading: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: AppColors.surface2(context),
                      shape: BoxShape.circle,
                      border: Border.all(color: borderColor),
                    ),
                    child: Icon(
                      Icons.archive_rounded,
                      color: AppColors.textPrimary(context),
                      size: 22,
                    ),
                  ),
                  title: const Text(
                    'Arquivadas',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  trailing: Text(
                    '$archivedCount',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: secondaryText,
                    ),
                  ),
                  onTap: () => setState(() => _showArchivedOnly = true),
                );
              }

              final chat = scopedChats[showArchivedRow ? index - 1 : index];
              return _buildChatRow(
                context: context,
                chat: chat,
                myUid: myUid,
                contactsByUid: contactsByUid,
                prefs: prefs,
                pendingUploads:
                    uploadsByChat[chat.chatId] ?? const <PendingMediaItem>[],
                hideReadReceipts: hideReadReceipts,
                secondaryText: secondaryText,
                accentColor: accentColor,
              );
            },
          ),
        );
      }
    }

    return PopScope(
      canPop: !_showArchivedOnly && !_isSearching,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_isSearching) {
          _toggleSearch();
        } else if (_showArchivedOnly) {
          setState(() => _showArchivedOnly = false);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: _isSearching
              ? TextField(
                  controller: _searchController,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: (value) => setState(() => _searchQuery = value),
                  decoration: InputDecoration(
                    hintText: 'Pesquisar conversas...',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 20),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                  ),
                )
              : Text(
                  _showArchivedOnly ? 'Arquivadas' : 'Conversas',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                  ),
                ),
          leading: _isSearching
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: _toggleSearch,
                )
              : (_showArchivedOnly
                  ? IconButton(
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () =>
                          setState(() => _showArchivedOnly = false),
                    )
                  : null),
          actions: [
            if (!_isSearching && !_showArchivedOnly) ...[
              IconButton(
                tooltip: 'Pesquisar conversas',
                icon: const Icon(Icons.search_rounded),
                onPressed: _toggleSearch,
              ),
              IconButton(
                tooltip: 'Nova conversa',
                icon: const Icon(Icons.add_rounded),
                onPressed: () => _openNewChatSheet(myUid),
              ),
            ],
          ],
        ),
        body: Column(
          children: [
            AnimatedSize(
              duration: disableAnims
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: isServerConnected
                  ? const SizedBox.shrink()
                  : Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.sm,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.14),
                        border: Border(
                          bottom: BorderSide(color: borderColor),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.8,
                              color: AppColors.warning,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            'Reconectando ao Zapi...',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? const Color(0xFFFBBF24)
                                  : const Color(0xFFB45309),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
            Expanded(child: bodyContent),
          ],
        ),
      ),
    );
  }
}
