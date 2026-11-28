import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/services/chat_preferences_service.dart';
import '../../../../core/services/media_cache_service.dart';
import '../../../../core/services/presence_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_exceptions.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/utils/zapi_toast.dart';
import '../../../../core/widgets/profile_banner.dart';
import '../../../../core/widgets/profile_header_actions.dart';
import '../../../../core/widgets/zapi_avatar.dart';
import '../../../auth/domain/app_user.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../chats/domain/chat_message.dart';
import '../../../chats/presentation/providers/chats_providers.dart';
import '../../../contacts/domain/app_contact.dart';
import '../../../contacts/presentation/providers/contacts_providers.dart';
import '../providers/profile_providers.dart';
import '../widgets/shared_media_sheet.dart';

class PeerProfileScreen extends ConsumerStatefulWidget {
  const PeerProfileScreen({
    super.key,
    required this.chatId,
  });

  final String chatId;

  @override
  ConsumerState<PeerProfileScreen> createState() => _PeerProfileScreenState();
}

class _PeerProfileScreenState extends ConsumerState<PeerProfileScreen> {
  bool _isUpdatingContact = false;
  bool _isUpdatingBlock = false;

  String get _myUid => ref.read(firebaseAuthProvider).currentUser?.uid ?? '';

  String get _peerUid {
    if (_myUid.isEmpty) return '';
    final parts = widget.chatId.split('_');
    if (parts.length == 2) {
      return parts[0] == _myUid ? parts[1] : parts[0];
    }
    return '';
  }

  Future<void> _copyText(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    await HapticFeedback.lightImpact();
  }

  void _openFullPhoto({
    required String title,
    String? photoBase64,
    String? photoUrl,
  }) {
    final cleanB64 = photoBase64?.trim();
    if ((cleanB64 == null || cleanB64.isEmpty) &&
        (photoUrl == null || photoUrl.trim().isEmpty)) {
      return;
    }

    showDialog<void>(
      context: context,
      builder: (dialogCtx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(AppSpacing.lg),
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
              child: (cleanB64 != null && cleanB64.isNotEmpty)
                  ? Image.memory(
                      base64Decode(
                        cleanB64.contains(',')
                            ? cleanB64.split(',').last
                            : cleanB64,
                      ),
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    )
                  : Image.network(photoUrl!, fit: BoxFit.contain),
            ),
            Positioned(
              top: AppSpacing.sm,
              right: AppSpacing.sm,
              child: IconButton(
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(dialogCtx),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
            Positioned(
              bottom: AppSpacing.md,
              left: AppSpacing.lg,
              right: AppSpacing.lg,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addToContacts(AppUser targetUser) async {
    if (_isUpdatingContact) return;
    setState(() => _isUpdatingContact = true);
    try {
      await ref
          .read(contactsControllerProvider.notifier)
          .addContact(targetUser: targetUser);
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } finally {
      if (mounted) setState(() => _isUpdatingContact = false);
    }
  }

  Future<void> _editNickname(AppContact contact) async {
    final controller = TextEditingController(text: contact.nickname ?? '');
    final updated = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Apelido do contato'),
        content: TextField(
          controller: controller,
          maxLength: 50,
          decoration: const InputDecoration(
            labelText: 'Apelido local',
            hintText: 'Deixe vazio para usar o nome original',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx, controller.text),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 350),
      controller.dispose,
    );
    if (updated == null) return;

    setState(() => _isUpdatingContact = true);
    try {
      await ref.read(contactsControllerProvider.notifier).updateNickname(
            contactUid: contact.contactUid,
            nickname: updated,
          );
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } finally {
      if (mounted) setState(() => _isUpdatingContact = false);
    }
  }

  Future<void> _toggleFavorite(AppContact contact, bool value) async {
    if (_isUpdatingContact) return;
    setState(() => _isUpdatingContact = true);
    try {
      await ref.read(contactsControllerProvider.notifier).setFavorite(
            contactUid: contact.contactUid,
            isFavorite: value,
          );
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } finally {
      if (mounted) setState(() => _isUpdatingContact = false);
    }
  }

  Future<void> _restoreRemovedContact(
    AppContact contact,
    AppUser targetUser,
  ) async {
    if (_myUid.isEmpty) return;
    try {
      await ref.read(contactsRepositoryProvider).addOrUpdateContact(
            ownerUid: _myUid,
            targetUser: targetUser,
            nickname: contact.nickname,
            isFavorite: contact.isFavorite,
          );
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    }
  }

  Future<void> _removeContact(
    AppContact contact,
    AppUser targetUser,
  ) async {
    if (_isUpdatingContact) return;
    setState(() => _isUpdatingContact = true);
    try {
      await ref
          .read(contactsControllerProvider.notifier)
          .removeContact(contact.contactUid);
      if (!mounted) return;
      ZapiToast.showUndo(
        context,
        message: '${contact.effectiveName} removido dos contatos',
        onUndo: () => _restoreRemovedContact(contact, targetUser),
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } finally {
      if (mounted) setState(() => _isUpdatingContact = false);
    }
  }

  Future<void> _toggleBlock({
    required String peerName,
    required bool currentlyBlocked,
  }) async {
    if (_isUpdatingBlock || _myUid.isEmpty || _peerUid.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(currentlyBlocked ? 'Desbloquear pessoa' : 'Bloquear pessoa'),
        content: Text(
          currentlyBlocked
              ? 'Permitir que $peerName envie mensagens para você novamente?'
              : '$peerName não poderá mais enviar mensagens para você até que seja desbloqueado.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: currentlyBlocked
                ? null
                : FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                    foregroundColor: Colors.white,
                  ),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: Text(currentlyBlocked ? 'Desbloquear' : 'Bloquear'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isUpdatingBlock = true);
    try {
      await ref.read(chatsRepositoryProvider).setUserBlocked(
            currentUid: _myUid,
            peerUid: _peerUid,
            chatId: widget.chatId,
            blocked: !currentlyBlocked,
          );
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } finally {
      if (mounted) setState(() => _isUpdatingBlock = false);
    }
  }

  static final RegExp _linkRegex = RegExp(
    r'(https?://[^\s]+|www\.[^\s]+)',
    caseSensitive: false,
  );

  List<({String url, ChatMessage message})> _extractSharedLinks(
    List<ChatMessage> messages,
  ) {
    final items = <({String url, ChatMessage message})>[];
    for (final msg in messages) {
      if (!msg.isText || msg.text.trim().isEmpty) continue;
      for (final match in _linkRegex.allMatches(msg.text)) {
        final raw = match.group(0)?.trim() ?? '';
        if (raw.isNotEmpty) {
          items.add((url: raw, message: msg));
        }
      }
    }
    return items;
  }

  Future<void> _openSharedMediaMessage(ChatMessage msg) async {
    final mediaId = msg.mediaId?.trim();
    if (mediaId == null || mediaId.isEmpty) {
      if (msg.isImage && (msg.thumbnailBase64?.trim().isNotEmpty ?? false)) {
        _openFullPhoto(
          title: msg.text.trim().isNotEmpty ? msg.text.trim() : 'Foto',
          photoBase64: msg.thumbnailBase64,
        );
      }
      return;
    }

    try {
      final file = await ref.read(mediaCacheServiceProvider).getOrFetchChatMedia(
            chatId: widget.chatId,
            mediaId: mediaId,
            mimeType: msg.mimeType,
            fileName: msg.fileName,
          );
      if (!mounted) return;
      if (file == null) {
        ZapiToast.showInfo(context, 'Mídia não disponível no momento.');
        return;
      }
      if (msg.isImage) {
        final b64 = base64Encode(await file.readAsBytes());
        if (!mounted) return;
        _openFullPhoto(
          title: msg.text.trim().isNotEmpty ? msg.text.trim() : 'Foto',
          photoBase64: b64,
        );
        return;
      }
      final result = await OpenFilex.open(file.path, type: msg.mimeType);
      if (!mounted) return;
      if (result.type != ResultType.done) {
        ZapiToast.showInfo(
          context,
          'Nenhum aplicativo encontrado para abrir este arquivo.',
        );
      }
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      ZapiToast.showError(context, 'Não foi possível abrir esta mídia agora.');
    }
  }

  void _openSharedMediaSheet({
    required List<ChatMessage> mediaItems,
    required List<ChatMessage> fileItems,
    required List<({String url, ChatMessage message})> linkItems,
    int initialTab = 0,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) => SharedMediaSheet(
        mediaItems: mediaItems,
        fileItems: fileItems,
        linkItems: linkItems,
        initialTab: initialTab,
        onOpenMedia: (msg) => _openSharedMediaMessage(msg),
        onCopyLink: (url) async {
          await _copyText(url);
          if (sheetCtx.mounted) {
            ZapiToast.showInfo(sheetCtx, 'Link copiado.');
          }
        },
      ),
    );
  }

  String _pluralize(int count, String singular, String plural) {
    return '$count ${count == 1 ? singular : plural}';
  }

  @override
  Widget build(BuildContext context) {
    final peerUid = _peerUid;
    final myUser = ref.watch(currentUserProfileProvider).value;
    final peerUser = ref.watch(peerUserProfileProvider(peerUid)).value;
    final thread = ref.watch(chatThreadProvider(widget.chatId)).value;
    final savedContact = ref.watch(contactsByUidProvider)[peerUid];
    final presence = ref.watch(userPresenceProvider(peerUid)).value ??
        UserPresence.offline;
    final isMuted = ref.watch(chatPreferencesProvider).isMuted(widget.chatId);
    final rawMessages = ref
            .watch(chatMessagesProvider((chatId: widget.chatId, limit: 100)))
            .value ??
        const <ChatMessage>[];
    final visibleMessages = rawMessages
        .where((m) => !m.deletedForEveryone && !m.isHiddenFor(_myUid))
        .toList();
    final sharedMedia =
        visibleMessages.where((m) => m.isImage || m.isVideo).toList();
    final sharedFiles = visibleMessages.where((m) => m.isFile).toList();
    final sharedLinks = _extractSharedLinks(visibleMessages);

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryText = AppColors.textSecondary(context);
    final borderColor = AppColors.border(context);
    final dangerColor = Theme.of(context).colorScheme.error;

    final threadProfile = thread?.profileFor(peerUid);
    final displayName = savedContact?.effectiveName ??
        peerUser?.displayName ??
        threadProfile?.displayName ??
        'Usuário Zapi';
    final username = peerUser?.username ??
        savedContact?.username ??
        threadProfile?.username ??
        '';
    final about = (peerUser?.about.trim().isNotEmpty ?? false)
        ? peerUser!.about.trim()
        : ((savedContact?.about.trim().isNotEmpty ?? false)
            ? savedContact!.about.trim()
            : (threadProfile?.about?.trim() ?? ''));
    final publicId = peerUser?.publicId ?? '';
    final bannerBase64 = peerUser?.bannerBase64;
    final photoBase64 = peerUser?.photoBase64 ??
        savedContact?.photoBase64 ??
        threadProfile?.photoBase64;
    final photoUrl = peerUser?.photoUrl ??
        savedContact?.photoUrl ??
        threadProfile?.photoUrl;

    final isBlockedByMe =
        (myUser?.blockedUids.contains(peerUid) ?? false) ||
            (thread?.isBlockedBy(_myUid) ?? false);

    final hideLastSeen = (myUser?.hideLastSeen ?? false) ||
        (peerUser?.hideLastSeen ?? false);
    final statusLabel = hideLastSeen
        ? null
        : (presence.online
            ? 'online agora'
            : DateFormatter.formatLastSeen(
                presence.lastSeen ?? peerUser?.lastSeen,
              ));

    final targetForContact = peerUser ??
        AppUser(
          uid: peerUid,
          displayName: displayName,
          username: username,
          about: about,
          photoBase64: photoBase64,
          photoUrl: photoUrl,
        );

    final hasCustomBanner =
        bannerBase64 != null && bannerBase64.trim().isNotEmpty;
    final topPadding = MediaQuery.paddingOf(context).top;
    final onDarkBackdrop = hasCustomBanner || isDark ||
        (photoBase64 != null && photoBase64.trim().isNotEmpty);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: Padding(
          padding: const EdgeInsets.only(left: AppSpacing.sm),
          child: Center(
            child: ProfileHeaderIconPill(
              icon: Icons.arrow_back_rounded,
              onDarkBackdrop: onDarkBackdrop,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xl),
        children: [
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 42),
                child: ProfileBanner(
                  bannerBase64: bannerBase64,
                  fallbackPhotoBase64: photoBase64,
                  fallbackSeed: displayName,
                  height: 176 + topPadding,
                ),
              ),
              ZapiAvatar(
                displayName: displayName,
                photoBase64: photoBase64,
                photoUrl: photoUrl,
                radius: 50,
                onTap: () => _openFullPhoto(
                  title: displayName,
                  photoBase64: photoBase64,
                  photoUrl: photoUrl,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Column(
              children: [
                Text(
                  displayName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (savedContact != null && savedContact.hasNickname) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    savedContact.displayName,
                    style: TextStyle(fontSize: 13, color: secondaryText),
                  ),
                ],
                if (username.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '@$username',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w400,
                      color: AppColors.emerald,
                    ),
                  ),
                ],
                if (statusLabel != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight:
                          presence.online ? FontWeight.w600 : FontWeight.w400,
                      color:
                          presence.online ? AppColors.emerald : secondaryText,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // 3 ações circulares: Mensagem, Silenciar, Buscar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _PeerCircularAction(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: 'Mensagem',
                  onTap: () => Navigator.of(context).pop('open_chat'),
                ),
                _PeerCircularAction(
                  icon: isMuted
                      ? Icons.notifications_off_rounded
                      : Icons.notifications_active_outlined,
                  label: isMuted ? 'Silenciado' : 'Silenciar',
                  active: isMuted,
                  onTap: () => ref
                      .read(chatPreferencesProvider.notifier)
                      .setChatMuted(widget.chatId, !isMuted),
                ),
                _PeerCircularAction(
                  icon: Icons.search_rounded,
                  label: 'Buscar',
                  onTap: () => Navigator.of(context).pop('search'),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.xl),
          Divider(height: 1, color: borderColor),

          // Recado e ID em linha limpa
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Recado',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: secondaryText,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  about.isNotEmpty ? about : AppConstants.defaultAbout,
                  style: const TextStyle(fontSize: 16, height: 1.35),
                ),
                if (publicId.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Icon(
                        Icons.qr_code_2_rounded,
                        size: 18,
                        color: secondaryText,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'ID: $publicId',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          _copyText(publicId);
                          ZapiToast.showInfo(context, 'ID copiado.');
                        },
                        child: const Text('Copiar'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Divider(height: 1, color: borderColor),

          // Mídias, arquivos e links
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Mídias, arquivos e links',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: secondaryText,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _openSharedMediaSheet(
                        mediaItems: sharedMedia,
                        fileItems: sharedFiles,
                        linkItems: sharedLinks,
                      ),
                      child: Text(
                        '${sharedMedia.length + sharedFiles.length + sharedLinks.length}',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final item in [
                      (
                        icon: Icons.photo_library_rounded,
                        label: _pluralize(sharedMedia.length, 'mídia', 'mídias'),
                        tab: 0,
                      ),
                      (
                        icon: Icons.insert_drive_file_rounded,
                        label:
                            _pluralize(sharedFiles.length, 'arquivo', 'arquivos'),
                        tab: 1,
                      ),
                      (
                        icon: Icons.link_rounded,
                        label: _pluralize(sharedLinks.length, 'link', 'links'),
                        tab: 2,
                      ),
                    ])
                      InkWell(
                        borderRadius: BorderRadius.circular(AppRadii.field),
                        onTap: () => _openSharedMediaSheet(
                          mediaItems: sharedMedia,
                          fileItems: sharedFiles,
                          linkItems: sharedLinks,
                          initialTab: item.tab,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                            vertical: AppSpacing.sm,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface(context),
                            borderRadius: BorderRadius.circular(AppRadii.field),
                            border: Border.all(color: borderColor),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                item.icon,
                                size: 16,
                                color: AppColors.textSecondary(context),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              Text(
                                item.label,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                if (sharedMedia.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  SizedBox(
                    height: 68,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount:
                          sharedMedia.length > 8 ? 8 : sharedMedia.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(width: AppSpacing.sm),
                      itemBuilder: (context, index) {
                        final msg = sharedMedia[index];
                        return SharedMediaThumbTile(
                          message: msg,
                          size: 68,
                          onTap: () => _openSharedMediaMessage(msg),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.sm),

          // Grupo de opções de contato
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Card(
              child: Column(
                children: [
                  if (savedContact == null)
                    ListTile(
                      enabled: !_isUpdatingContact,
                      leading: const Icon(Icons.person_add_alt_1_rounded),
                      title: const Text('Adicionar aos contatos'),
                      trailing: _isUpdatingContact
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.chevron_right_rounded),
                      onTap: () => _addToContacts(targetForContact),
                    )
                  else ...[
                    SwitchListTile(
                      secondary: Icon(
                        savedContact.isFavorite
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: savedContact.isFavorite
                            ? AppColors.warning
                            : null,
                      ),
                      title: const Text('Amigo favorito'),
                      subtitle: const Text(
                        'Destacar e permitir Status privados',
                      ),
                      value: savedContact.isFavorite,
                      onChanged: _isUpdatingContact
                          ? null
                          : (val) => _toggleFavorite(savedContact, val),
                    ),
                    Divider(height: 1, color: borderColor),
                    ListTile(
                      enabled: !_isUpdatingContact,
                      leading: const Icon(Icons.edit_rounded),
                      title: const Text('Editar apelido'),
                      subtitle: savedContact.hasNickname
                          ? Text('Atual: ${savedContact.nickname}')
                          : null,
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _editNickname(savedContact),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: AppSpacing.lg),

          // Ações de perigo em vermelho no final
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Card(
              child: Column(
                children: [
                  if (savedContact != null) ...[
                    ListTile(
                      enabled: !_isUpdatingContact,
                      leading: Icon(
                        Icons.person_remove_rounded,
                        color: dangerColor,
                      ),
                      title: Text(
                        'Remover dos contatos',
                        style: TextStyle(
                          color: dangerColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onTap: () =>
                          _removeContact(savedContact, targetForContact),
                    ),
                    Divider(height: 1, color: borderColor),
                  ],
                  ListTile(
                    enabled: !_isUpdatingBlock,
                    leading: Icon(
                      isBlockedByMe
                          ? Icons.lock_open_rounded
                          : Icons.block_rounded,
                      color: dangerColor,
                    ),
                    title: Text(
                      isBlockedByMe
                          ? 'Desbloquear $displayName'
                          : 'Bloquear $displayName',
                      style: TextStyle(
                        color: dangerColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onTap: () => _toggleBlock(
                      peerName: displayName,
                      currentlyBlocked: isBlockedByMe,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PeerCircularAction extends StatelessWidget {
  const _PeerCircularAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final accentColor = AppColors.accentOf(context);
    final borderColor = AppColors.border(context);

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadii.field),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: active
                    ? accentColor.withValues(alpha: 0.14)
                    : AppColors.surface(context),
                shape: BoxShape.circle,
                border: Border.all(
                  color: active ? accentColor : borderColor,
                ),
              ),
              child: Icon(
                icon,
                size: 22,
                color: active ? accentColor : AppColors.textPrimary(context),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: active ? accentColor : AppColors.textSecondary(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
