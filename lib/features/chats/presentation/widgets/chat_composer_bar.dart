import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../stickers/domain/zapi_sticker.dart';
import '../../../stickers/presentation/widgets/sticker_tray.dart';
import '../../domain/chat_message.dart';
import 'chat_slash_commands_bar.dart';
import 'reply_preview_bar.dart';
import 'voice_recorder_bar.dart';

class ChatComposerBar extends StatelessWidget {
  const ChatComposerBar({
    super.key,
    required this.textController,
    required this.focusNode,
    required this.voiceController,
    required this.hasTextInput,
    required this.isSending,
    required this.enterToSend,
    required this.showStickerTray,
    required this.isViewOnceMode,
    required this.slashQuery,
    required this.replyingTo,
    required this.onCancelReply,
    required this.onCancelViewOnce,
    required this.onSlashCommandSelected,
    required this.onTextChanged,
    required this.onSendText,
    required this.onToggleStickerTray,
    required this.onFieldTap,
    required this.onOpenAttachMenu,
    required this.onOpenCamera,
    required this.onEmojiSelected,
    required this.onStickerSelected,
  });

  final TextEditingController textController;
  final FocusNode focusNode;
  final VoiceRecorderController voiceController;
  final bool hasTextInput;
  final bool isSending;
  final bool enterToSend;
  final bool showStickerTray;
  final bool isViewOnceMode;
  final String? slashQuery;
  final ReplyQuote? replyingTo;
  final VoidCallback onCancelReply;
  final VoidCallback onCancelViewOnce;
  final ValueChanged<ChatSlashCommand> onSlashCommandSelected;
  final ValueChanged<String> onTextChanged;
  final VoidCallback onSendText;
  final VoidCallback onToggleStickerTray;
  final VoidCallback onFieldTap;
  final VoidCallback onOpenAttachMenu;
  final VoidCallback onOpenCamera;
  final ValueChanged<String> onEmojiSelected;
  final ValueChanged<ZapiSticker> onStickerSelected;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryText = AppColors.textSecondary(context);
    final accentColor = AppColors.accentOf(context);
    final borderColor = AppColors.border(context);
    final fieldBg = AppColors.surface(context);

    return SafeArea(
      top: false,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerMove: (e) {
          if (voiceController.isRecording && !voiceController.isLocked) {
            voiceController.handlePointerMove(e);
          }
        },
        onPointerUp: (_) => voiceController.handlePointerUpOrCancel(),
        onPointerCancel: (_) => voiceController.handlePointerUpOrCancel(),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.background(context),
            border: Border(
              top: BorderSide(color: borderColor, width: 1),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isViewOnceMode)
                Container(
                  margin: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.md,
                    0,
                  ),
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.xs,
                    AppSpacing.xs,
                    AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: fieldBg,
                    borderRadius: BorderRadius.circular(AppRadii.field),
                    border: Border.all(color: accentColor),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.looks_one_rounded,
                        size: 18,
                        color: accentColor,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Modo secreto ativo — próximo envio abre só 1 vez',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary(context),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Desativar modo secreto',
                        visualDensity: VisualDensity.compact,
                        onPressed: onCancelViewOnce,
                        icon: const Icon(Icons.close_rounded, size: 17),
                      ),
                    ],
                  ),
                ),
              if (slashQuery != null && !voiceController.isActive)
                ChatSlashCommandsBar(
                  query: slashQuery!,
                  onSelect: onSlashCommandSelected,
                ),
              if (replyingTo != null)
                ReplyPreviewBar(
                  quote: replyingTo!,
                  onCancel: onCancelReply,
                ),
              AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.bottomCenter,
                  children: [
                    ...previousChildren,
                    if (currentChild != null) currentChild,
                  ],
                ),
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: child,
                ),
                child: voiceController.isActive
                    ? VoiceRecordingBar(
                        key: ValueKey(
                          voiceController.isPreviewing
                              ? 'preview'
                              : (voiceController.isLocked
                                  ? 'locked'
                                  : 'recording'),
                        ),
                        controller: voiceController,
                      )
                    : Padding(
                        key: const ValueKey('composer'),
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.sm,
                          AppSpacing.sm,
                          AppSpacing.md,
                          AppSpacing.sm,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: TextField(
                                controller: textController,
                                focusNode: focusNode,
                                minLines: 1,
                                maxLines: 5,
                                textCapitalization: TextCapitalization.sentences,
                                textInputAction: enterToSend
                                    ? TextInputAction.send
                                    : TextInputAction.newline,
                                onSubmitted:
                                    enterToSend ? (_) => onSendText() : null,
                                onTap: onFieldTap,
                                onChanged: onTextChanged,
                                style: const TextStyle(fontSize: 16),
                                decoration: InputDecoration(
                                  hintText: isViewOnceMode
                                      ? 'Mensagem secreta (1x)...'
                                      : 'Mensagem',
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.xs,
                                    vertical: AppSpacing.md,
                                  ),
                                  prefixIcon: IconButton(
                                    tooltip: showStickerTray
                                        ? 'Teclado'
                                        : 'Emojis e figurinhas',
                                    onPressed: onToggleStickerTray,
                                    icon: Icon(
                                      showStickerTray
                                          ? Icons.keyboard_rounded
                                          : Icons.sentiment_satisfied_alt_rounded,
                                      color: showStickerTray
                                          ? accentColor
                                          : secondaryText,
                                    ),
                                  ),
                                  suffixIcon: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip:
                                            'Anexos, enquete, secreto ou spoiler',
                                        onPressed: onOpenAttachMenu,
                                        icon: Icon(
                                          Icons.attach_file_rounded,
                                          color: secondaryText,
                                        ),
                                      ),
                                      if (!hasTextInput)
                                        IconButton(
                                          tooltip: 'Câmera e mídia',
                                          onPressed: onOpenCamera,
                                          icon: Icon(
                                            Icons.camera_alt_rounded,
                                            color: secondaryText,
                                          ),
                                        ),
                                    ],
                                  ),
                                  filled: true,
                                  fillColor: isDark
                                      ? AppColors.darkSurfaceAlt
                                      : fieldBg,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadii.field,
                                    ),
                                    borderSide: BorderSide(color: borderColor),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadii.field,
                                    ),
                                    borderSide: BorderSide(color: borderColor),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadii.field,
                                    ),
                                    borderSide: BorderSide(color: borderColor),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            if (hasTextInput)
                              SizedBox(
                                width: 48,
                                height: 48,
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    shape: const CircleBorder(),
                                    minimumSize: const Size(48, 48),
                                  ),
                                  onPressed: isSending ? null : onSendText,
                                  child: const Icon(
                                    Icons.send_rounded,
                                    size: 21,
                                  ),
                                ),
                              )
                            else
                              Listener(
                                onPointerDown: (e) =>
                                    voiceController.handlePointerDown(context, e),
                                child: AnimatedScale(
                                  scale:
                                      voiceController.isHoldingMic ? 1.15 : 1.0,
                                  duration: const Duration(milliseconds: 110),
                                  curve: Curves.easeOutCubic,
                                  child: Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: accentColor,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.mic_rounded,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onPrimary,
                                      size: 22,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
              ),
              if (showStickerTray && !voiceController.isActive)
                StickerTray(
                  onEmojiSelected: onEmojiSelected,
                  onStickerSelected: onStickerSelected,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
