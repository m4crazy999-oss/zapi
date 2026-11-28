import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/services/app_update_service.dart';
import '../../../../core/services/chat_preferences_service.dart';
import '../../../../core/services/media_cache_service.dart';
import '../../../../core/services/presence_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_provider.dart';
import '../../../../core/utils/app_exceptions.dart';
import '../../../../core/utils/chat_id_helper.dart';
import '../../../../core/utils/image_helper.dart';
import '../../../../core/utils/qr_code_encoder.dart';
import '../../../../core/utils/validators.dart';
import '../../../../core/utils/zapi_toast.dart';
import '../../../../core/widgets/chat_wallpaper.dart';
import '../../../../core/widgets/profile_banner.dart';
import '../../../../core/widgets/update_dialog.dart';
import '../../../../core/widgets/zapi_avatar.dart';
import '../../../../core/widgets/zapi_text_field.dart';
import '../../../auth/domain/app_user.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../chats/domain/chat_thread.dart';
import '../../../chats/presentation/providers/chats_providers.dart';
import '../../../contacts/presentation/providers/contacts_providers.dart';
import '../../../profile/presentation/providers/profile_providers.dart';
import '../../../settings/presentation/widgets/app_lock_sheet.dart';
import '../../../settings/presentation/widgets/settings_dialogs.dart';

class MeScreen extends ConsumerStatefulWidget {
  const MeScreen({super.key});

  @override
  ConsumerState<MeScreen> createState() => _MeScreenState();
}

class _MeScreenState extends ConsumerState<MeScreen> with WidgetsBindingObserver {
  bool _isUploadingPhoto = false;
  bool _isUploadingBanner = false;
  bool _isSyncingId = false;
  String? _idSyncError;
  int? _cacheBytes;
  bool _isClearingCache = false;
  bool _isCheckingUpdate = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshCacheSize();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshCacheSize();
    }
  }

  Future<void> _refreshCacheSize() async {
    final bytes =
        await ref.read(mediaCacheServiceProvider).computeCacheSizeBytes();
    if (mounted) {
      setState(() => _cacheBytes = bytes);
    }
  }

  String _formatCacheSize(int? bytes) {
    if (bytes == null) return 'Calculando...';
    if (bytes <= 0) return '0 KB em uso';
    if (bytes < 1024) return '$bytes B em uso';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB em uso';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB em uso';
  }

  Future<void> _syncOrGenerateId() async {
    if (_isSyncingId) return;
    setState(() {
      _isSyncingId = true;
      _idSyncError = null;
    });
    try {
      await ref
          .read(profileControllerProvider.notifier)
          .syncAccountAndGenerateId();
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() => _idSyncError = e.message);
      ZapiToast.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      const msg = 'Não foi possível gerar o ID agora. Tente novamente.';
      setState(() => _idSyncError = msg);
      ZapiToast.showError(context, msg);
    } finally {
      if (mounted) setState(() => _isSyncingId = false);
    }
  }

  Future<void> _handlePhotoSource(ImageSource source) async {
    try {
      setState(() => _isUploadingPhoto = true);
      final compressedBytes =
          await ImageHelper.pickCropAndCompressAvatar(context, source);
      if (compressedBytes == null) {
        if (mounted) setState(() => _isUploadingPhoto = false);
        return;
      }
      await ref
          .read(profileControllerProvider.notifier)
          .uploadPhoto(compressedBytes);
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      ZapiToast.showError(
        context,
        'Não foi possível atualizar a foto de perfil.',
      );
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  Future<void> _handleRemovePhoto() async {
    try {
      setState(() => _isUploadingPhoto = true);
      await ref.read(profileControllerProvider.notifier).removePhoto();
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  Future<void> _handlePickBanner() async {
    try {
      setState(() => _isUploadingBanner = true);
      final compressedBytes =
          await ImageHelper.pickCropAndCompressBanner(context);
      if (compressedBytes == null) {
        if (mounted) setState(() => _isUploadingBanner = false);
        return;
      }
      await ref
          .read(profileControllerProvider.notifier)
          .uploadBanner(compressedBytes);
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      ZapiToast.showError(
        context,
        'Não foi possível atualizar o banner agora.',
      );
    } finally {
      if (mounted) setState(() => _isUploadingBanner = false);
    }
  }

  Future<void> _handleRemoveBanner() async {
    try {
      setState(() => _isUploadingBanner = true);
      await ref.read(profileControllerProvider.notifier).removeBanner();
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } finally {
      if (mounted) setState(() => _isUploadingBanner = false);
    }
  }

  void _showPhotoOptions(AppUser user) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text('Tirar foto com a câmera'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _handlePhotoSource(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Escolher foto ou GIF da galeria'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _handlePhotoSource(ImageSource.gallery);
              },
            ),
            if (user.hasPhoto)
              ListTile(
                leading: Icon(
                  Icons.delete_rounded,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  'Remover foto atual',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _handleRemovePhoto();
                },
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }

  void _showBannerOptions(AppUser user) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Escolher banner da galeria'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _handlePickBanner();
              },
            ),
            if (user.hasBanner)
              ListTile(
                leading: Icon(
                  Icons.delete_rounded,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  'Remover banner atual',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _handleRemoveBanner();
                },
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }

  Future<void> _openEditProfileSheet(AppUser user) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetCtx) => _EditProfileSheet(user: user),
    );
  }

  Future<void> _copyIdentifier(String value, {String message = 'Copiado.'}) async {
    await Clipboard.setData(ClipboardData(text: value));
    await HapticFeedback.lightImpact();
    if (!mounted) return;
    ZapiToast.showInfo(context, message);
  }

  Future<void> _shareIdentifiers(AppUser user) async {
    final lines = <String>['Me adicione no Zapi!'];
    if (user.publicId.isNotEmpty) {
      lines.add('Meu ID: ${user.publicId}');
    }
    if (user.username.isNotEmpty) {
      lines.add('Meu @usuário: @${user.username}');
    }
    await Share.share(lines.join('\n'));
  }

  void _showQrCodeDialog(AppUser user) {
    final codeValue =
        user.publicId.isNotEmpty ? user.publicId : '@${user.username}';
    final qrPayload = 'zapi:$codeValue';
    final qrMatrix = QrCodeEncoder.encode(qrPayload);
    showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        final accent = AppColors.accentOf(dialogCtx);
        final secondaryText = AppColors.textSecondary(dialogCtx);
        return AlertDialog(
          title: const Text('Meu QR Code'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppRadii.card),
                  border: Border.all(color: AppColors.border(dialogCtx)),
                ),
                child: CustomPaint(
                  size: const Size(192, 192),
                  painter: _ZapiQrPainter(matrix: qrMatrix),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                user.displayName,
                textAlign: TextAlign.center,
                style: Theme.of(dialogCtx).textTheme.titleMedium,
              ),
              if (user.username.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '@${user.username}',
                  style: TextStyle(color: accent, fontWeight: FontWeight.w600),
                ),
              ],
              if (user.publicId.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                SelectableText(
                  user.publicId,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.0,
                    color: secondaryText,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton.icon(
              onPressed: () => _copyIdentifier(
                codeValue,
                message: 'Código copiado.',
              ),
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('Copiar'),
            ),
            TextButton.icon(
              onPressed: () => _shareIdentifiers(user),
              icon: const Icon(Icons.share_rounded, size: 18),
              label: const Text('Compartilhar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Fechar'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _setShowLastSeen(bool visible) async {
    try {
      final hide = !visible;
      await ref
          .read(profileControllerProvider.notifier)
          .updatePrivacy(hideLastSeen: hide);
      await ref.read(presenceServiceProvider).setHideLastSeen(hide);
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      ZapiToast.showError(
        context,
        'Não foi possível atualizar sua privacidade agora.',
      );
    }
  }

  Future<void> _setShowReadReceipts(bool visible) async {
    try {
      await ref
          .read(profileControllerProvider.notifier)
          .updatePrivacy(hideReadReceipts: !visible);
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      ZapiToast.showError(
        context,
        'Não foi possível atualizar sua privacidade agora.',
      );
    }
  }

  String _addPrivacyLabel(String value) => switch (value) {
        'idOnly' => 'Somente meu ID exclusivo',
        'usernameOnly' => 'Somente meu @usuário',
        _ => 'Todos (@usuário e ID)',
      };

  Future<void> _openAddPrivacyPicker(String currentValue) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) {
        const options = [
          (
            value: 'all',
            title: 'Todos (@usuário e ID)',
            subtitle: 'Qualquer pessoa pode te encontrar pelo @ ou pelo ID.',
          ),
          (
            value: 'idOnly',
            title: 'Somente meu ID exclusivo',
            subtitle: 'Apenas quem tiver seu código ZP-... consegue te adicionar.',
          ),
          (
            value: 'usernameOnly',
            title: 'Somente meu @usuário',
            subtitle: 'Busca liberada apenas pelo seu @usuário público.',
          ),
        ];
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(
                  'Quem pode me adicionar',
                  style: Theme.of(sheetCtx).textTheme.titleMedium,
                ),
              ),
              ...options.map(
                (opt) => RadioListTile<String>(
                  value: opt.value,
                  groupValue: currentValue,
                  title: Text(opt.title),
                  subtitle: Text(opt.subtitle),
                  onChanged: (val) => Navigator.pop(sheetCtx, val),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
          ),
        );
      },
    );
    if (picked == null || picked == currentValue) return;
    try {
      await ref
          .read(profileControllerProvider.notifier)
          .updatePrivacy(addPrivacy: picked);
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      ZapiToast.showError(
        context,
        'Não foi possível atualizar esta preferência agora.',
      );
    }
  }

  Future<void> _openBlockedContactsSheet(List<String> blockedUids) async {
    final myUid = ref.read(firebaseAuthProvider).currentUser?.uid ?? '';
    final firestore = ref.read(firebaseFirestoreProvider);
    final peerFutures = <String, Future<AppUser?>>{};
    Future<AppUser?> loadBlockedUser(String uid) => peerFutures.putIfAbsent(
          uid,
          () async {
            try {
              final snap = await firestore
                  .collection(AppConstants.usersCollection)
                  .doc(uid)
                  .get()
                  .timeout(const Duration(seconds: 5));
              return snap.exists ? AppUser.fromFirestore(snap) : null;
            } catch (_) {
              return null;
            }
          },
        );

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) {
        return Consumer(
          builder: (context, sheetRef, _) {
            final currentBlocked =
                sheetRef.watch(currentUserProfileProvider).value?.blockedUids ??
                    blockedUids;
            final contactsByUid = sheetRef.watch(contactsByUidProvider);

            return SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                    child: Text(
                      'Contatos bloqueados',
                      style: Theme.of(sheetCtx).textTheme.titleMedium,
                    ),
                  ),
                  if (currentBlocked.isEmpty)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 16, 20, 32),
                      child: Text(
                        'Nenhum contato bloqueado no momento.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 360),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: currentBlocked.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final blockedUid = currentBlocked[index];
                          final contact = contactsByUid[blockedUid];
                          return FutureBuilder<AppUser?>(
                            future: contact != null
                                ? null
                                : loadBlockedUser(blockedUid),
                            builder: (context, snap) {
                              final peer = snap.data;
                              final label = contact?.effectiveName ??
                                  peer?.displayName ??
                                  'Usuário Zapi';
                              final sub = (peer?.username.isNotEmpty ?? false)
                                  ? '@${peer!.username}'
                                  : ((contact?.username.isNotEmpty ?? false)
                                      ? '@${contact!.username}'
                                      : '');
                              return ListTile(
                                leading: ZapiAvatar(
                                  displayName: label,
                                  photoBase64:
                                      peer?.photoBase64 ?? contact?.photoBase64,
                                  photoUrl: peer?.photoUrl ?? contact?.photoUrl,
                                  radius: 20,
                                ),
                                title: Text(label),
                                subtitle: sub.isNotEmpty ? Text(sub) : null,
                                trailing: TextButton(
                                  onPressed: myUid.isEmpty
                                      ? null
                                      : () async {
                                          try {
                                            await sheetRef
                                                .read(chatsRepositoryProvider)
                                                .setUserBlocked(
                                                  currentUid: myUid,
                                                  peerUid: blockedUid,
                                                  chatId: ChatIdHelper
                                                      .buildDirectChatId(
                                                    myUid,
                                                    blockedUid,
                                                  ),
                                                  blocked: false,
                                                );
                                          } on AppException catch (e) {
                                            if (sheetCtx.mounted) {
                                              ZapiToast.showError(
                                                sheetCtx,
                                                e.message,
                                              );
                                            }
                                          }
                                        },
                                  child: const Text('Desbloquear'),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openArchivedChatsSheet() async {
    final myUid = ref.read(firebaseAuthProvider).currentUser?.uid ?? '';
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) {
        return Consumer(
          builder: (context, sheetRef, _) {
            final archivedIds =
                sheetRef.watch(chatPreferencesProvider).archivedChatIds;
            final allChats =
                sheetRef.watch(userChatsProvider).value ?? const <ChatThread>[];
            final archivedChats = allChats
                .where((c) => archivedIds.contains(c.chatId))
                .toList();
            final contactsByUid = sheetRef.watch(contactsByUidProvider);

            return SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                    child: Text(
                      'Conversas arquivadas',
                      style: Theme.of(sheetCtx).textTheme.titleMedium,
                    ),
                  ),
                  if (archivedChats.isEmpty)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 16, 20, 32),
                      child: Text(
                        'Nenhuma conversa arquivada no momento.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 360),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: archivedChats.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final thread = archivedChats[index];
                          final peerUid = thread.otherParticipantUid(myUid);
                          final contact = contactsByUid[peerUid];
                          final profile = thread.profileFor(peerUid);
                          final name = contact?.effectiveName ??
                              profile?.displayName ??
                              'Conversa';
                          return ListTile(
                            leading: ZapiAvatar(
                              displayName: name,
                              photoBase64:
                                  contact?.photoBase64 ?? profile?.photoBase64,
                              photoUrl: contact?.photoUrl ?? profile?.photoUrl,
                              radius: 20,
                            ),
                            title: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: thread.lastMessage.trim().isNotEmpty
                                ? Text(
                                    thread.lastMessage,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  )
                                : null,
                            trailing: TextButton(
                              onPressed: () => sheetRef
                                  .read(chatPreferencesProvider.notifier)
                                  .setChatArchived(thread.chatId, false),
                              child: const Text('Desarquivar'),
                            ),
                            onTap: () {
                              Navigator.pop(sheetCtx);
                              context.push('/chats/${thread.chatId}');
                            },
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ),
            );
          },
        );
      },
    );
  }

  String _autoDownloadLabel(String mode) => switch (mode) {
        'wifi' => 'Somente no Wi-Fi',
        'never' => 'Nunca (baixar sob demanda)',
        _ => 'Sempre (Wi-Fi e dados móveis)',
      };

  Future<void> _openAutoDownloadPicker(String currentValue) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) {
        const options = [
          (
            value: 'always',
            title: 'Sempre (Wi-Fi e dados móveis)',
            subtitle: 'Baixa mídias recebidas automaticamente.',
          ),
          (
            value: 'wifi',
            title: 'Somente no Wi-Fi',
            subtitle: 'Economiza seu plano de dados móveis.',
          ),
          (
            value: 'never',
            title: 'Nunca (sob demanda)',
            subtitle: 'Baixa somente quando você tocar na mídia.',
          ),
        ];
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Text(
                  'Download automático de mídia',
                  style: Theme.of(sheetCtx).textTheme.titleMedium,
                ),
              ),
              ...options.map(
                (opt) => RadioListTile<String>(
                  value: opt.value,
                  groupValue: currentValue,
                  title: Text(opt.title),
                  subtitle: Text(opt.subtitle),
                  onChanged: (val) => Navigator.pop(sheetCtx, val),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
          ),
        );
      },
    );
    if (picked == null) return;
    await ref
        .read(chatPreferencesProvider.notifier)
        .setAutoDownloadMedia(picked);
  }

  Future<void> _openWallpaperPicker() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetCtx) {
        return Consumer(
          builder: (context, sheetRef, _) {
            final selected = sheetRef.watch(chatWallpaperProvider);
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Fundo das conversas',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: ChatWallpaperPreset.all.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 1.25,
                      ),
                      itemBuilder: (context, index) {
                        final preset = ChatWallpaperPreset.all[index];
                        return ChatWallpaperSwatch(
                          preset: preset,
                          selected: preset.id == selected.id,
                          onTap: () {
                            sheetRef
                                .read(appearanceProvider.notifier)
                                .setWallpaper(preset.id);
                            Navigator.pop(sheetCtx);
                          },
                        );
                      },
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

  Future<void> _confirmClearCache() async {
    if (_isClearingCache) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Limpar cache de mídia'),
        content: const Text(
          'Os arquivos temporários de fotos, vídeos e áudios salvos no aparelho serão apagados. Você poderá baixá-los novamente nas conversas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('Limpar agora'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isClearingCache = true);
    try {
      await ref.read(mediaCacheServiceProvider).clearAllCache();
      await _refreshCacheSize();
      if (!mounted) return;
      ZapiToast.showInfo(context, 'Cache limpo com sucesso.');
    } finally {
      if (mounted) setState(() => _isClearingCache = false);
    }
  }

  Future<void> _openChangePasswordDialog() async {
    final result = await showDialog<({String current, String next})>(
      context: context,
      builder: (_) => SettingsChangePasswordDialog(
        onForgotPassword: _sendResetLinkToMyEmail,
      ),
    );
    if (result == null) return;

    try {
      await ref.read(authControllerProvider.notifier).changePassword(
            currentPassword: result.current,
            newPassword: result.next,
          );
      if (!mounted) return;
      ZapiToast.showInfo(context, 'Senha atualizada com sucesso.');
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      ZapiToast.showError(context, 'Não foi possível alterar sua senha agora.');
    }
  }

  Future<void> _sendResetLinkToMyEmail() async {
    final email = ref.read(privateAccountEmailProvider).value?.trim() ??
        ref.read(firebaseAuthProvider).currentUser?.email?.trim() ??
        '';

    if (email.isEmpty) {
      if (mounted) context.push('/forgot-password');
      return;
    }

    try {
      await ref.read(authControllerProvider.notifier).sendPasswordReset(email);
      if (!mounted) return;
      ZapiToast.showInfo(
        context,
        'Link de recuperação enviado para $email (confira também o Spam).',
      );
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      ZapiToast.showError(
        context,
        'Não foi possível enviar o link de recuperação.',
      );
    }
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sair da conta'),
        content: const Text(
          'Você poderá entrar novamente a qualquer momento com seu e-mail e senha.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sair'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    try {
      await ref.read(authControllerProvider.notifier).signOut();
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      ZapiToast.showError(context, 'Não foi possível sair da conta agora.');
    }
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmedPassword = await showDialog<String>(
      context: context,
      builder: (_) => const SettingsDeleteAccountDialog(),
    );

    if (confirmedPassword == null || confirmedPassword.isEmpty) return;

    try {
      await ref
          .read(authControllerProvider.notifier)
          .deleteAccount(confirmedPassword);
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      ZapiToast.showError(
        context,
        'Não foi possível excluir sua conta agora.',
      );
    }
  }

  Future<void> _checkForUpdatesManually() async {
    if (_isCheckingUpdate) return;
    setState(() => _isCheckingUpdate = true);
    try {
      final service = ref.read(appUpdateServiceProvider);
      final update = await service.checkForUpdate(throwOnError: true);
      if (!mounted) return;
      if (update != null) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => UpdateRequiredScreen(
              update: update,
              updateService: service,
            ),
          ),
        );
      } else {
        ZapiToast.showInfo(context, 'Você já está na versão mais recente.');
      }
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      ZapiToast.showError(
        context,
        'Não foi possível verificar atualizações agora.',
      );
    } finally {
      if (mounted) setState(() => _isCheckingUpdate = false);
    }
  }

  void _showWhatsNewSheet(String cleanVersion) {
    final secondaryText = AppColors.textSecondary(context);
    const highlights = [
      (
        icon: Icons.palette_outlined,
        title: 'Visual próprio e renovado',
        body:
            'Paleta limpa, listas com linhas finas, bolhas agrupadas e fundo sólido padrão personalizável.',
      ),
      (
        icon: Icons.person_outline_rounded,
        title: 'Tudo em Eu',
        body:
            'Perfil, banner, QR Code, privacidade, aparência e notificações reunidos em uma única aba.',
      ),
      (
        icon: Icons.graphic_eq_rounded,
        title: 'Áudios e mídias aprimorados',
        body:
            'Ondas de áudio fiéis a cada gravação e carregamento mais estável de miniaturas compartilhadas.',
      ),
    ];

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'O que há de novo (v$cleanVersion)',
                style: Theme.of(sheetCtx).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.lg),
              ...highlights.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.surface2(sheetCtx),
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.border(sheetCtx)),
                        ),
                        child: Icon(
                          item.icon,
                          size: 18,
                          color: AppColors.textPrimary(sheetCtx),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.body,
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.35,
                                color: secondaryText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              FilledButton(
                onPressed: () => Navigator.pop(sheetCtx),
                child: const Text('Entendi'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(currentUserProfileProvider);
    final currentUser = profileAsync.value;
    final privateEmail = ref.watch(privateAccountEmailProvider).value ??
        ref.watch(firebaseAuthProvider).currentUser?.email ??
        '';
    final rawVersion = ref.watch(appVersionLabelProvider).value ?? '1.0.0';
    final cleanVersion = rawVersion.split(' ').first;
    final themeMode = ref.watch(themeModeProvider);
    final wallpaper = ref.watch(chatWallpaperProvider);
    final selectedAccent = ref.watch(accentPresetProvider);
    final chatPrefs = ref.watch(chatPreferencesProvider);
    final allChats =
        ref.watch(userChatsProvider).value ?? const <ChatThread>[];
    final archivedCount = allChats
        .where((c) => chatPrefs.archivedChatIds.contains(c.chatId))
        .length;
    final isAuthBusy = ref.watch(authControllerProvider).isLoading;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryText = AppColors.textSecondary(context);
    final borderColor = AppColors.border(context);
    final accent = AppColors.accentOf(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Eu'),
        actions: [
          if (currentUser != null) ...[
            IconButton(
              tooltip: 'Meu QR Code',
              onPressed: () => _showQrCodeDialog(currentUser),
              icon: const Icon(Icons.qr_code_rounded),
            ),
            IconButton(
              tooltip: 'Editar perfil',
              onPressed: () => _openEditProfileSheet(currentUser),
              icon: const Icon(Icons.edit_outlined),
            ),
          ],
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.xl,
            ),
            children: [
              // BLOCO DE PERFIL (Foto, Banner, Nome, @usuário, ID)
              profileAsync.when(
                loading: () => const Card(
                  child: Padding(
                    padding: EdgeInsets.all(AppSpacing.xl),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
                error: (_, __) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      children: [
                        Text(
                          'Não foi possível carregar seu perfil.',
                          style: TextStyle(color: secondaryText),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        FilledButton(
                          onPressed: _isSyncingId ? null : _syncOrGenerateId,
                          child: const Text('Tentar novamente'),
                        ),
                      ],
                    ),
                  ),
                ),
                data: (user) {
                  if (user == null) {
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Concluir perfil',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              _idSyncError ??
                                  'Toque abaixo para criar seus dados e gerar seu ID.',
                              style: TextStyle(
                                fontSize: 13,
                                color: _idSyncError != null
                                    ? Theme.of(context).colorScheme.error
                                    : secondaryText,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            FilledButton(
                              onPressed: _isSyncingId ? null : _syncOrGenerateId,
                              child: Text(
                                _isSyncingId
                                    ? 'Sincronizando...'
                                    : 'Concluir perfil e gerar ID',
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final hasPublicId = user.publicId.trim().isNotEmpty;
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.bottomLeft,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 38),
                              child: GestureDetector(
                                onTap: _isUploadingBanner
                                    ? null
                                    : () => _showBannerOptions(user),
                                child: Stack(
                                  children: [
                                    ProfileBanner(
                                      bannerBase64: user.bannerBase64,
                                      fallbackPhotoBase64: user.photoBase64,
                                      fallbackSeed: user.displayName,
                                      height: 120,
                                    ),
                                    Positioned(
                                      right: AppSpacing.md,
                                      top: AppSpacing.md,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: AppSpacing.md,
                                          vertical: AppSpacing.xs + 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.surface(context)
                                              .withValues(alpha: 0.9),
                                          borderRadius: BorderRadius.circular(
                                            AppRadii.pill,
                                          ),
                                          border: Border.all(color: borderColor),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.wallpaper_rounded,
                                              size: 14,
                                              color: AppColors.textPrimary(
                                                context,
                                              ),
                                            ),
                                            const SizedBox(width: AppSpacing.xs),
                                            Text(
                                              _isUploadingBanner
                                                  ? 'Enviando...'
                                                  : 'Banner',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.textPrimary(
                                                  context,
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
                            Positioned(
                              left: AppSpacing.lg,
                              bottom: 0,
                              child: Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.surface(context),
                                    width: 3,
                                  ),
                                ),
                                child: ZapiAvatar(
                                  displayName: user.displayName,
                                  photoBase64: user.photoBase64,
                                  photoUrl: user.photoUrl,
                                  radius: 40,
                                  showEditBadge: true,
                                  isLoading: _isUploadingPhoto,
                                  onTap: () => _showPhotoOptions(user),
                                ),
                              ),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.lg,
                            AppSpacing.md,
                            AppSpacing.lg,
                            AppSpacing.lg,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user.displayName,
                                style:
                                    Theme.of(context).textTheme.headlineSmall,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                '@${user.username}',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: secondaryText,
                                ),
                              ),
                              if (user.about.trim().isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.sm),
                                Text(
                                  user.about.trim(),
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                              const SizedBox(height: AppSpacing.md),
                              const Divider(height: 1),
                              const SizedBox(height: AppSpacing.md),
                              if (hasPublicId)
                                Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'ID',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall,
                                          ),
                                          const SizedBox(height: 2),
                                          SelectableText(
                                            user.publicId,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600,
                                              letterSpacing: 0.6,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Copiar ID',
                                      onPressed: () => _copyIdentifier(
                                        user.publicId,
                                        message: 'ID copiado.',
                                      ),
                                      icon: const Icon(Icons.copy_rounded),
                                    ),
                                    IconButton(
                                      tooltip: 'Compartilhar',
                                      onPressed: () => _shareIdentifiers(user),
                                      icon: const Icon(Icons.share_outlined),
                                    ),
                                  ],
                                )
                              else
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _idSyncError ??
                                            'ID exclusivo ainda não gerado.',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: _idSyncError != null
                                              ? Theme.of(context)
                                                  .colorScheme
                                                  .error
                                              : secondaryText,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    TextButton(
                                      onPressed: _isSyncingId
                                          ? null
                                          : _syncOrGenerateId,
                                      child: Text(
                                        _isSyncingId
                                            ? 'Gerando...'
                                            : 'Gerar ID',
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: AppSpacing.xl),

              // 1. CONTA
              _SectionTitle(label: 'Conta', color: secondaryText),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.alternate_email_rounded),
                      title: const Text('E-mail da conta'),
                      subtitle: Text(
                        privateEmail.isNotEmpty
                            ? '$privateEmail (visível só para você)'
                            : 'Visível apenas para você',
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      enabled: !isAuthBusy,
                      leading: const Icon(Icons.password_rounded),
                      title: const Text('Alterar senha'),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: secondaryText,
                      ),
                      onTap: _openChangePasswordDialog,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      enabled: !isAuthBusy,
                      leading: const Icon(Icons.logout_rounded),
                      title: const Text('Sair da conta'),
                      onTap: _confirmSignOut,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      enabled: !isAuthBusy,
                      leading: Icon(
                        Icons.delete_forever_rounded,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      title: Text(
                        'Excluir minha conta',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onTap: _confirmDeleteAccount,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              // 2. PRIVACIDADE E SEGURANÇA
              _SectionTitle(
                label: 'Privacidade e segurança',
                color: secondaryText,
              ),
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      secondary: const Icon(Icons.visibility_outlined),
                      title: const Text('Visto por último e online'),
                      subtitle: const Text(
                        'Mostra quando você está online ou ativo recentemente.',
                      ),
                      value: !(currentUser?.hideLastSeen ?? false),
                      onChanged: currentUser == null ? null : _setShowLastSeen,
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.done_all_rounded),
                      title: const Text('Confirmação de leitura'),
                      subtitle: const Text(
                        'Envia e exibe quando as mensagens foram lidas.',
                      ),
                      value: !(currentUser?.hideReadReceipts ?? false),
                      onChanged:
                          currentUser == null ? null : _setShowReadReceipts,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      enabled: currentUser != null,
                      leading: const Icon(Icons.person_search_outlined),
                      title: const Text('Quem pode me adicionar'),
                      subtitle: Text(
                        _addPrivacyLabel(currentUser?.addPrivacy ?? 'all'),
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: secondaryText,
                      ),
                      onTap: currentUser == null
                          ? null
                          : () => _openAddPrivacyPicker(currentUser.addPrivacy),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.lock_outline_rounded),
                      title: const Text('Bloqueio do app'),
                      subtitle: Text(
                        chatPrefs.hasAppLockConfigured
                            ? (chatPrefs.appLockUseDeviceBiometric
                                ? 'Ativo com PIN e biometria'
                                : 'Ativo com PIN de 4 dígitos')
                            : 'Desativado',
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: secondaryText,
                      ),
                      onTap: () => AppLockSheet.show(context),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.block_rounded),
                      title: const Text('Contatos bloqueados'),
                      subtitle: Text(
                        (currentUser?.blockedUids.isEmpty ?? true)
                            ? 'Nenhum contato bloqueado'
                            : '${currentUser!.blockedUids.length} bloqueado(s)',
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: secondaryText,
                      ),
                      onTap: () => _openBlockedContactsSheet(
                        currentUser?.blockedUids ?? const [],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              // 3. CONVERSAS E NOTIFICAÇÕES
              _SectionTitle(label: 'Conversas', color: secondaryText),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.notifications_outlined),
                      title: const Text('Notificações'),
                      subtitle: const Text('Som, vibração e prévia'),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: secondaryText,
                      ),
                      onTap: () => context.push('/me/notifications'),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.wallpaper_rounded),
                      title: const Text('Fundo das conversas'),
                      subtitle: Text(wallpaper.name),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              color: wallpaper.previewAccent,
                              shape: BoxShape.circle,
                              border: Border.all(color: borderColor),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: secondaryText,
                          ),
                        ],
                      ),
                      onTap: _openWallpaperPicker,
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.format_size_rounded, size: 20),
                              SizedBox(width: AppSpacing.md),
                              Text(
                                'Tamanho da fonte nas mensagens',
                                style: TextStyle(
                                  fontWeight: FontWeight.w500,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<String>(
                              showSelectedIcon: false,
                              segments: const [
                                ButtonSegment(
                                  value: 'small',
                                  label: Text('Pequena'),
                                ),
                                ButtonSegment(
                                  value: 'medium',
                                  label: Text('Média'),
                                ),
                                ButtonSegment(
                                  value: 'large',
                                  label: Text('Grande'),
                                ),
                              ],
                              selected: {chatPrefs.chatFontSize},
                              onSelectionChanged: (selection) {
                                ref
                                    .read(chatPreferencesProvider.notifier)
                                    .setChatFontSize(selection.first);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.keyboard_return_rounded),
                      title: const Text('Enter para enviar'),
                      subtitle: const Text(
                        'A tecla Enter do teclado envia a mensagem diretamente.',
                      ),
                      value: chatPrefs.enterToSend,
                      onChanged: (value) => ref
                          .read(chatPreferencesProvider.notifier)
                          .setEnterToSend(value),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.download_for_offline_outlined),
                      title: const Text('Download automático de mídia'),
                      subtitle: Text(
                        _autoDownloadLabel(chatPrefs.autoDownloadMedia),
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: secondaryText,
                      ),
                      onTap: () =>
                          _openAutoDownloadPicker(chatPrefs.autoDownloadMedia),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.archive_outlined),
                      title: const Text('Conversas arquivadas'),
                      subtitle: Text(
                        archivedCount == 0
                            ? 'Nenhuma conversa arquivada'
                            : '$archivedCount arquivada(s)',
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: secondaryText,
                      ),
                      onTap: _openArchivedChatsSheet,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              // 4. APARÊNCIA
              _SectionTitle(label: 'Aparência', color: secondaryText),
              Card(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.palette_outlined, size: 20),
                              SizedBox(width: AppSpacing.md),
                              Text(
                                'Tema',
                                style: TextStyle(
                                  fontWeight: FontWeight.w500,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<ThemeMode>(
                              showSelectedIcon: false,
                              segments: const [
                                ButtonSegment(
                                  value: ThemeMode.system,
                                  label: Text('Sistema'),
                                ),
                                ButtonSegment(
                                  value: ThemeMode.light,
                                  label: Text('Claro'),
                                ),
                                ButtonSegment(
                                  value: ThemeMode.dark,
                                  label: Text('Escuro'),
                                ),
                              ],
                              selected: {themeMode},
                              onSelectionChanged: (selection) {
                                ref
                                    .read(appearanceProvider.notifier)
                                    .setThemeMode(selection.first);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.color_lens_outlined,
                                size: 20,
                                color: accent,
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Text(
                                  'Cor de destaque (${selectedAccent.label})',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w500,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Wrap(
                            spacing: AppSpacing.md,
                            runSpacing: AppSpacing.sm,
                            children: AccentPreset.values.map((preset) {
                              final isSelected = preset.id == selectedAccent.id;
                              final swatchColor = isDark
                                  ? preset.primaryDark
                                  : preset.primaryLight;
                              return InkWell(
                                borderRadius:
                                    BorderRadius.circular(AppRadii.pill),
                                onTap: () => ref
                                    .read(appearanceProvider.notifier)
                                    .setAccent(preset),
                                child: Tooltip(
                                  message: preset.label,
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: swatchColor,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: isSelected
                                            ? AppColors.textPrimary(context)
                                            : Colors.transparent,
                                        width: 2,
                                      ),
                                    ),
                                    child: isSelected
                                        ? Icon(
                                            Icons.check_rounded,
                                            size: 20,
                                            color: isDark
                                                ? preset.onPrimaryDark
                                                : Colors.white,
                                          )
                                        : null,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              // 5. ARMAZENAMENTO
              _SectionTitle(label: 'Armazenamento', color: secondaryText),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.storage_outlined),
                  title: const Text('Cache de mídia local'),
                  subtitle: Text(_formatCacheSize(_cacheBytes)),
                  trailing: _isClearingCache
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : TextButton(
                          onPressed: (_cacheBytes ?? 0) > 0
                              ? _confirmClearCache
                              : null,
                          child: const Text('Limpar cache'),
                        ),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              // 6. SOBRE
              _SectionTitle(label: 'Sobre', color: secondaryText),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.info_outline_rounded),
                      title: const Text('Versão do Zapi'),
                      subtitle: Text('Versão $cleanVersion'),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      enabled: !_isCheckingUpdate,
                      leading: const Icon(Icons.system_update_rounded),
                      title: const Text('Verificar atualizações'),
                      trailing: _isCheckingUpdate
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              Icons.chevron_right_rounded,
                              color: secondaryText,
                            ),
                      onTap: _checkForUpdatesManually,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.new_releases_outlined),
                      title: const Text('O que há de novo'),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: secondaryText,
                      ),
                      onTap: () => _showWhatsNewSheet(cleanVersion),
                    ),
                  ],
                ),
              ),
              if (isAuthBusy) ...[
                const SizedBox(height: AppSpacing.lg),
                const Center(child: CircularProgressIndicator()),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: AppSpacing.xs, bottom: AppSpacing.sm),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _EditProfileSheet extends ConsumerStatefulWidget {
  const _EditProfileSheet({required this.user});

  final AppUser user;

  @override
  ConsumerState<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends ConsumerState<_EditProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _usernameController;
  late final TextEditingController _aboutController;

  bool? _usernameAvailable;
  bool _checkingUsername = false;
  String _lastCheckedUsername = '';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.user.displayName);
    _usernameController = TextEditingController(text: widget.user.username);
    _aboutController = TextEditingController(text: widget.user.about);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _aboutController.dispose();
    super.dispose();
  }

  Future<void> _checkUsername(String value) async {
    final normalized = Validators.normalizeUsername(value);
    if (normalized == widget.user.username ||
        Validators.validateUsername(normalized) != null) {
      if (mounted) {
        setState(() {
          _usernameAvailable = null;
          _checkingUsername = false;
          _lastCheckedUsername = normalized;
        });
      }
      return;
    }

    setState(() {
      _checkingUsername = true;
      _lastCheckedUsername = normalized;
    });

    try {
      final available = await ref
          .read(authRepositoryProvider)
          .isUsernameAvailable(normalized);
      if (mounted && _lastCheckedUsername == normalized) {
        setState(() {
          _usernameAvailable = available;
          _checkingUsername = false;
        });
      }
    } catch (_) {
      if (mounted && _lastCheckedUsername == normalized) {
        setState(() {
          _usernameAvailable = null;
          _checkingUsername = false;
        });
      }
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await ref.read(profileControllerProvider.notifier).updateProfile(
            displayName: _nameController.text,
            username: _usernameController.text,
            about: _aboutController.text,
          );
      if (!mounted) return;
      Navigator.pop(context);
      ZapiToast.showInfo(context, 'Perfil atualizado.');
    } on AppException catch (e) {
      if (!mounted) return;
      ZapiToast.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      ZapiToast.showError(
        context,
        'Não foi possível salvar seu perfil agora.',
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final secondaryText = AppColors.textSecondary(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.xs,
          AppSpacing.lg,
          AppSpacing.xl + bottomInset,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Editar perfil',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.lg),
                ZapiTextField(
                  controller: _nameController,
                  label: 'Nome de exibição',
                  prefixIcon: Icons.person_outline_rounded,
                  enabled: !_saving,
                  maxLength: AppConstants.maxDisplayNameLength,
                  validator: Validators.validateDisplayName,
                ),
                const SizedBox(height: AppSpacing.md),
                ZapiTextField(
                  controller: _usernameController,
                  label: 'Nome de usuário',
                  prefixText: '@',
                  prefixIcon: Icons.alternate_email_rounded,
                  enabled: !_saving,
                  onChanged: _checkUsername,
                  validator: Validators.validateUsername,
                ),
                if (_checkingUsername || _usernameAvailable != null)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs, left: 4),
                    child: Row(
                      children: [
                        if (_checkingUsername) ...[
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Text(
                            'Verificando @usuário...',
                            style: TextStyle(fontSize: 12, color: secondaryText),
                          ),
                        ] else if (_usernameAvailable == true) ...[
                          const Icon(
                            Icons.check_circle_rounded,
                            size: 16,
                            color: AppColors.success,
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            '@usuário disponível!',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.success,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ] else if (_usernameAvailable == false) ...[
                          Icon(
                            Icons.cancel_rounded,
                            size: 16,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Este @usuário já está em uso.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context).colorScheme.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: AppSpacing.md),
                ZapiTextField(
                  controller: _aboutController,
                  label: 'Recado',
                  hint: 'Escreva algo sobre você',
                  prefixIcon: Icons.format_quote_rounded,
                  enabled: !_saving,
                  maxLength: AppConstants.maxAboutLength,
                  maxLines: 2,
                  validator: Validators.validateAbout,
                ),
                const SizedBox(height: AppSpacing.lg),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Salvar alterações'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ZapiQrPainter extends CustomPainter {
  const _ZapiQrPainter({required this.matrix});

  final QrCodeMatrix matrix;

  @override
  void paint(Canvas canvas, Size size) {
    const quietModules = 2;
    final totalModules = matrix.size + quietModules * 2;
    final module = size.width / totalModules;
    final paint = Paint()..color = const Color(0xFF14171A);

    for (var r = 0; r < matrix.size; r++) {
      for (var c = 0; c < matrix.size; c++) {
        if (!matrix.isDark(r, c)) continue;
        canvas.drawRect(
          Rect.fromLTWH(
            (c + quietModules) * module,
            (r + quietModules) * module,
            module + 0.35,
            module + 0.35,
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ZapiQrPainter oldDelegate) =>
      oldDelegate.matrix != matrix;
}
