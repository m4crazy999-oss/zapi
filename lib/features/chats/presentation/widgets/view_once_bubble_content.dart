import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/services/app_lock_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/rich_message_text.dart';
import '../../domain/chat_message.dart';

class ViewOnceBubbleContent extends StatelessWidget {
  const ViewOnceBubbleContent({
    super.key,
    required this.message,
    required this.isMine,
    required this.currentUid,
    required this.peerUid,
    required this.isDark,
    required this.textColor,
    required this.secondaryText,
    this.onOpenOnce,
  });

  final ChatMessage message;
  final bool isMine;
  final String currentUid;
  final String peerUid;
  final bool isDark;
  final Color textColor;
  final Color secondaryText;
  final VoidCallback? onOpenOnce;

  @override
  Widget build(BuildContext context) {
    final accentColor = Theme.of(context).colorScheme.primary;
    final openedByMe = !isMine && message.wasOpenedBy(currentUid);
    final openedByPeer = isMine && message.wasOpenedBy(peerUid);

    String title;
    String subtitle;
    IconData icon;
    bool interactive = false;

    if (isMine) {
      icon = openedByPeer
          ? Icons.visibility_rounded
          : Icons.looks_one_rounded;
      title = openedByPeer
          ? 'Mensagem secreta visualizada'
          : 'Mensagem secreta enviada';
      subtitle = openedByPeer
          ? 'Já foi aberta pelo contato'
          : 'Só pode ser aberta 1 vez';
    } else if (openedByMe) {
      icon = Icons.lock_outline_rounded;
      title = 'Mensagem secreta expirada';
      subtitle = 'Você já abriu este conteúdo';
    } else {
      icon = Icons.looks_one_rounded;
      title = _mediaLabel();
      subtitle = 'Toque para abrir uma única vez';
      interactive = true;
    }

    final pillBg = isDark
        ? Colors.black.withValues(alpha: 0.24)
        : Colors.white.withValues(alpha: 0.65);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: interactive ? onOpenOnce : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: pillBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: interactive
                  ? accentColor.withValues(alpha: 0.55)
                  : (isDark
                      ? Colors.white.withValues(alpha: 0.1)
                      : Colors.black.withValues(alpha: 0.08)),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: interactive
                      ? accentColor.withValues(alpha: 0.16)
                      : secondaryText.withValues(alpha: 0.12),
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: interactive ? accentColor : secondaryText,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: interactive ? textColor : secondaryText,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11.5,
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
    );
  }

  String _mediaLabel() {
    switch (message.type) {
      case MessageTypes.image:
        return 'Foto secreta';
      case MessageTypes.video:
        return 'Vídeo secreto';
      case MessageTypes.audio:
        return 'Áudio secreto';
      case MessageTypes.file:
        return 'Arquivo secreto';
      default:
        return 'Mensagem secreta';
    }
  }
}

Future<void> showSecretTextViewerDialog({
  required BuildContext context,
  required String senderLabel,
  required String text,
}) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  await AppLockBridge.setScreenSecure(true);
  if (!context.mounted) {
    unawaited(AppLockBridge.setScreenSecure(false));
    return;
  }
  try {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.looks_one_rounded, color: AppColors.emerald),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Mensagem secreta · $senderLabel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RichMessageText(
              text: text,
              isDark: isDark,
              baseStyle: TextStyle(
                fontSize: 16,
                height: 1.4,
                color: isDark
                    ? AppColors.darkTextPrimary
                    : AppColors.lightTextPrimary,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Ao fechar, esta mensagem não poderá ser aberta novamente.',
              style: TextStyle(
                fontSize: 11.5,
                color: isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  } finally {
    unawaited(AppLockBridge.setScreenSecure(false));
  }
}
