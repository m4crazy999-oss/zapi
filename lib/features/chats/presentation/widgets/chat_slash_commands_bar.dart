import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

enum ChatSlashCommand {
  poll,
  viewOnce,
  spoiler,
}

class ChatSlashCommandsBar extends StatelessWidget {
  const ChatSlashCommandsBar({
    super.key,
    required this.query,
    required this.onSelect,
  });

  final String query;
  final ValueChanged<ChatSlashCommand> onSelect;

  static const _items = <({
    ChatSlashCommand command,
    String slash,
    String title,
    String subtitle,
    IconData icon,
  })>[
    (
      command: ChatSlashCommand.poll,
      slash: '/enquete',
      title: 'Criar enquete',
      subtitle: 'Votação ao vivo com opções',
      icon: Icons.poll_rounded,
    ),
    (
      command: ChatSlashCommand.viewOnce,
      slash: '/secreta',
      title: 'Mensagem secreta',
      subtitle: 'Abre apenas 1 vez e bloqueia depois',
      icon: Icons.visibility_off_rounded,
    ),
    (
      command: ChatSlashCommand.spoiler,
      slash: '/spoiler',
      title: 'Inserir ||spoiler||',
      subtitle: 'Texto oculto que revela ao tocar',
      icon: Icons.blur_on_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final normalized = query.trim().toLowerCase();
    final filtered = _items.where((item) {
      if (normalized == '/') return true;
      return item.slash.startsWith(normalized) ||
          item.title.toLowerCase().contains(normalized.replaceFirst('/', ''));
    }).toList();

    if (filtered.isEmpty) return const SizedBox.shrink();

    final secondaryText = AppColors.textSecondary(context);

    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        0,
      ),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(AppRadii.field),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: filtered.map((item) {
          return ListTile(
            dense: true,
            visualDensity: VisualDensity.compact,
            leading: Icon(item.icon, size: 20, color: AppColors.emerald),
            title: Row(
              children: [
                Text(
                  item.slash,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: AppColors.emerald,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            subtitle: Text(
              item.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: secondaryText),
            ),
            onTap: () => onSelect(item.command),
          );
        }).toList(),
      ),
    );
  }
}
