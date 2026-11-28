import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/services/chat_preferences_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../../core/widgets/rich_message_text.dart';
import '../../../stickers/presentation/widgets/zapi_sticker_image.dart';
import '../../domain/chat_message.dart';
import 'audio_bubble_content.dart';
import 'media_bubble_contents.dart';
import 'poll_bubble_content.dart';
import 'view_once_bubble_content.dart';

class MessageStatusIcon extends StatelessWidget {
  const MessageStatusIcon({
    super.key,
    required this.status,
    this.size = 15,
  });

  final MessageStatus status;
  final double size;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mutedColor = AppColors.textSecondary(context);

    switch (status) {
      case MessageStatus.failed:
        return Icon(
          Icons.error_rounded,
          size: size,
          color: Theme.of(context).colorScheme.error,
        );
      case MessageStatus.sending:
        return Icon(
          Icons.access_time_rounded,
          size: size - 1,
          color: mutedColor,
        );
      case MessageStatus.sent:
        return Icon(
          Icons.done_rounded,
          size: size,
          color: mutedColor,
        );
      case MessageStatus.delivered:
        return Icon(
          Icons.done_all_rounded,
          size: size,
          color: mutedColor,
        );
      case MessageStatus.read:
        return Icon(
          Icons.done_all_rounded,
          size: size,
          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
        );
    }
  }
}

class MessageBubble extends ConsumerWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    required this.currentUid,
    required this.peerUid,
    required this.onLongPress,
    this.senderLabel = 'Contato',
    this.onImageTap,
    this.onVideoTap,
    this.onCancelUpload,
    this.onRetryUpload,
    this.onAudioStarted,
    this.onReactionTap,
    this.onPollVote,
    this.onViewOnceTap,
    this.highlightQuery = '',
    this.hideReadReceipts = false,
    this.isFirstInGroup = true,
    this.isLastInGroup = true,
    this.showTimestamp = true,
    this.animateEntrance = false,
  });

  final ChatMessage message;
  final bool isMine;
  final String currentUid;
  final String peerUid;
  final String senderLabel;
  final VoidCallback onLongPress;
  final VoidCallback? onImageTap;
  final VoidCallback? onVideoTap;
  final VoidCallback? onCancelUpload;
  final VoidCallback? onRetryUpload;
  final VoidCallback? onAudioStarted;
  final ValueChanged<String>? onReactionTap;
  final ValueChanged<int>? onPollVote;
  final VoidCallback? onViewOnceTap;
  final String highlightQuery;
  final bool hideReadReceipts;
  final bool isFirstInGroup;
  final bool isLastInGroup;
  final bool showTimestamp;
  final bool animateEntrance;

  MessageStatus _visibleStatus() {
    final raw = message.effectiveStatus;
    if (hideReadReceipts && raw == MessageStatus.read) {
      return MessageStatus.delivered;
    }
    return raw;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final messageFontSize =
        ref.watch(chatPreferencesProvider.select((s) => s.messageFontSize));
    final accentColor = AppColors.accentOf(context);
    final borderColor = AppColors.border(context);

    if (message.isSticker && !message.deletedForEveryone) {
      return _StickerBubble(
        message: message,
        isMine: isMine,
        currentUid: currentUid,
        isDark: isDark,
        accentColor: accentColor,
        visibleStatus: _visibleStatus(),
        onLongPress: onLongPress,
        onReactionTap: onReactionTap,
      );
    }

    final bubbleColor = isMine
        ? (isDark
            ? accentColor.withValues(alpha: 0.22)
            : Color.lerp(AppColors.lightSurface, accentColor, 0.14)!)
        : AppColors.surface(context);

    final textColor = AppColors.textPrimary(context);
    final secondaryText = AppColors.textSecondary(context);

    final quoteBg = isMine
        ? (isDark
            ? Colors.black.withValues(alpha: 0.22)
            : Colors.black.withValues(alpha: 0.05))
        : AppColors.surface2(context);

    final compactMedia = (message.isImage || message.isVideo) &&
        !message.isViewOnce &&
        !message.deletedForEveryone;
    final reactionCounts = message.deletedForEveryone
        ? const <String, int>{}
        : message.reactionCounts;
    final myReaction = message.reactionFor(currentUid);

    final effectiveShowTimestamp = showTimestamp ||
        isLastInGroup ||
        message.isUploading ||
        message.uploadFailed ||
        message.deletedForEveryone ||
        message.isViewOnce;

    final bubbleBody = Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.md,
          isFirstInGroup ? AppSpacing.sm : 2,
          AppSpacing.md,
          isLastInGroup ? AppSpacing.xs : 1,
        ),
        child: Column(
          crossAxisAlignment:
              isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onLongPress: onLongPress,
              child: Container(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.78,
                ),
                padding: compactMedia
                    ? const EdgeInsets.fromLTRB(4, 4, 4, 6)
                    : const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.sm,
                        AppSpacing.md,
                        AppSpacing.sm,
                      ),
                decoration: BoxDecoration(
                  color: bubbleColor,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(AppRadii.bubble),
                    topRight: const Radius.circular(AppRadii.bubble),
                    bottomLeft: Radius.circular(
                      !isMine && isLastInGroup
                          ? AppRadii.bubbleTail
                          : AppRadii.bubble,
                    ),
                    bottomRight: Radius.circular(
                      isMine && isLastInGroup
                          ? AppRadii.bubbleTail
                          : AppRadii.bubble,
                    ),
                  ),
                  border: Border.all(
                    color: isMine
                        ? accentColor.withValues(alpha: isDark ? 0.35 : 0.25)
                        : borderColor,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (message.isForwarded && !message.deletedForEveryone) ...[
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: AppSpacing.xs,
                          left: compactMedia ? AppSpacing.xs : 0,
                          right: compactMedia ? AppSpacing.xs : 0,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.forward_rounded,
                              size: 13,
                              color: secondaryText,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Text(
                              'Encaminhada',
                              style: TextStyle(
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                                fontWeight: FontWeight.w400,
                                color: secondaryText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (message.replyTo != null &&
                        !message.deletedForEveryone) ...[
                      Container(
                        width: double.infinity,
                        margin: EdgeInsets.only(
                          bottom: AppSpacing.sm,
                          left: compactMedia ? AppSpacing.xs : 0,
                          right: compactMedia ? AppSpacing.xs : 0,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: AppSpacing.xs,
                        ),
                        decoration: BoxDecoration(
                          color: quoteBg,
                          borderRadius: BorderRadius.circular(AppRadii.field),
                          border: Border(
                            left: BorderSide(
                              color: isMine ? accentColor : AppColors.emerald,
                              width: 3,
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              message.replyTo!.senderName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color:
                                    isMine ? accentColor : AppColors.emerald,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              message.replyTo!.text,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: secondaryText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (message.deletedForEveryone)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.block_rounded,
                            size: 15,
                            color: secondaryText,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            isMine
                                ? 'Você apagou esta mensagem'
                                : 'Mensagem apagada',
                            style: TextStyle(
                              fontSize: (messageFontSize - 1).clamp(13, 16),
                              fontStyle: FontStyle.italic,
                              color: secondaryText,
                            ),
                          ),
                        ],
                      )
                    else if (message.isViewOnce)
                      ViewOnceBubbleContent(
                        message: message,
                        isMine: isMine,
                        currentUid: currentUid,
                        peerUid: peerUid,
                        isDark: isDark,
                        textColor: textColor,
                        secondaryText: secondaryText,
                        onOpenOnce: onViewOnceTap,
                      )
                    else if (message.isPoll)
                      PollBubbleContent(
                        message: message,
                        currentUid: currentUid,
                        isMine: isMine,
                        isDark: isDark,
                        textColor: textColor,
                        secondaryText: secondaryText,
                        onVoteOption: onPollVote,
                      )
                    else if (message.isImage)
                      ImageBubbleContent(
                        message: message,
                        textColor: textColor,
                        fontSize: messageFontSize,
                        onImageTap: onImageTap,
                        onCancelUpload: onCancelUpload,
                        onRetryUpload: onRetryUpload,
                      )
                    else if (message.isVideo)
                      VideoBubbleContent(
                        message: message,
                        textColor: textColor,
                        fontSize: messageFontSize,
                        onVideoTap: onVideoTap,
                        onCancelUpload: onCancelUpload,
                        onRetryUpload: onRetryUpload,
                      )
                    else if (message.isFile)
                      FileBubbleContent(
                        message: message,
                        isMine: isMine,
                        isDark: isDark,
                        textColor: textColor,
                        secondaryText: secondaryText,
                        onCancelUpload: onCancelUpload,
                        onRetryUpload: onRetryUpload,
                      )
                    else if (message.isAudio)
                      AudioBubbleContent(
                        message: message,
                        isMine: isMine,
                        currentUid: currentUid,
                        peerUid: peerUid,
                        senderLabel: senderLabel,
                        isDark: isDark,
                        textColor: textColor,
                        secondaryText: secondaryText,
                        onCancelUpload: onCancelUpload,
                        onRetryUpload: onRetryUpload,
                        onAudioStarted: onAudioStarted,
                      )
                    else
                      RichMessageText(
                        text: message.text,
                        isDark: isDark,
                        highlightQuery: highlightQuery,
                        baseStyle: TextStyle(
                          fontSize: messageFontSize,
                          height: 1.32,
                          color: textColor,
                        ),
                      ),
                    if (effectiveShowTimestamp) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: compactMedia ? AppSpacing.xs : 0,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              DateFormatter.formatTime(message.effectiveTime),
                              style: TextStyle(
                                fontSize: 12,
                                color: secondaryText,
                              ),
                            ),
                            if (isMine && !message.deletedForEveryone) ...[
                              const SizedBox(width: AppSpacing.xs),
                              MessageStatusIcon(status: _visibleStatus()),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (reactionCounts.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: _ReactionsStrip(
                  counts: reactionCounts,
                  myReaction: myReaction,
                  isDark: isDark,
                  accentColor: accentColor,
                  onTap: onReactionTap,
                ),
              ),
          ],
        ),
      ),
    );

    if (!animateEntrance || MediaQuery.disableAnimationsOf(context)) {
      return bubbleBody;
    }

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) {
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 12),
            child: child,
          ),
        );
      },
      child: bubbleBody,
    );
  }
}

class _ReactionsStrip extends StatelessWidget {
  const _ReactionsStrip({
    required this.counts,
    required this.myReaction,
    required this.isDark,
    required this.accentColor,
    this.onTap,
  });

  final Map<String, int> counts;
  final String? myReaction;
  final bool isDark;
  final Color accentColor;
  final ValueChanged<String>? onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = AppColors.border(context);
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: AppSpacing.xs,
      children: counts.entries.map((entry) {
        final selected = myReaction == entry.key;
        return GestureDetector(
          onTap: onTap == null ? null : () => onTap!(entry.key),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: 2,
            ),
            decoration: BoxDecoration(
              color: selected
                  ? accentColor.withValues(alpha: isDark ? 0.25 : 0.14)
                  : AppColors.surface(context),
              borderRadius: BorderRadius.circular(AppRadii.field),
              border: Border.all(color: selected ? accentColor : borderColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(entry.key, style: const TextStyle(fontSize: 13)),
                if (entry.value > 1) ...[
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    '${entry.value}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: selected
                          ? accentColor
                          : AppColors.textSecondary(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _StickerBubble extends StatelessWidget {
  const _StickerBubble({
    required this.message,
    required this.isMine,
    required this.currentUid,
    required this.isDark,
    required this.accentColor,
    required this.visibleStatus,
    required this.onLongPress,
    this.onReactionTap,
  });

  final ChatMessage message;
  final bool isMine;
  final String currentUid;
  final bool isDark;
  final Color accentColor;
  final MessageStatus visibleStatus;
  final VoidCallback onLongPress;
  final ValueChanged<String>? onReactionTap;

  @override
  Widget build(BuildContext context) {
    final secondaryText = AppColors.textSecondary(context);
    final borderColor = AppColors.border(context);

    final hasLegacyUrl = (message.mediaId == null || message.mediaId!.isEmpty) &&
        (message.mediaUrl != null && message.mediaUrl!.isNotEmpty);
    final reactionCounts = message.reactionCounts;

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: onLongPress,
        onTap: onLongPress,
        child: Container(
          margin: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: Column(
            crossAxisAlignment:
                isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (message.isForwarded) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.forward_rounded,
                        size: 13,
                        color: secondaryText,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Text(
                        'Encaminhada',
                        style: TextStyle(
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                          color: secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              hasLegacyUrl
                  ? Image.network(
                      message.mediaUrl!,
                      width: 148,
                      height: 148,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const SizedBox(
                        width: 148,
                        height: 148,
                        child: Icon(Icons.sticky_note_2_rounded, size: 54),
                      ),
                    )
                  : ZapiStickerImage(
                      chatId: message.chatId,
                      mediaId: message.mediaId,
                      mimeType: message.mimeType ?? 'image/webp',
                      size: 148,
                    ),
              const SizedBox(height: AppSpacing.xs),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface(context),
                  borderRadius: BorderRadius.circular(AppRadii.field),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      DateFormatter.formatTime(message.effectiveTime),
                      style: TextStyle(fontSize: 11, color: secondaryText),
                    ),
                    if (isMine) ...[
                      const SizedBox(width: AppSpacing.xs),
                      MessageStatusIcon(
                        status: visibleStatus,
                        size: 14,
                      ),
                    ],
                  ],
                ),
              ),
              if (reactionCounts.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                _ReactionsStrip(
                  counts: reactionCounts,
                  myReaction: message.reactionFor(currentUid),
                  isDark: isDark,
                  accentColor: accentColor,
                  onTap: onReactionTap,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
