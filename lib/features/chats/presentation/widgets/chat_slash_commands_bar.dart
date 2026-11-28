import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

enum ChatSlashCommand {
  poll,
  viewOnce,
  spoiler,
  zapinhoSuggest,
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
    (
      command: ChatSlashCommand.zapinhoSuggest,
      slash: '/zapinho',
      title: 'Zapinho · sugerir resposta',
      subtitle: 'Gera 3 respostas rápidas para o papo',
      icon: Icons.auto_awesome_rounded,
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

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryText =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurfaceAlt : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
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
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    color: AppColors.emerald,
                  ),
                ),
                const SizedBox(width: 8),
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
              style: TextStyle(fontSize: 11.5, color: secondaryText),
            ),
            onTap: () => onSelect(item.command),
          );
        }).toList(),
      ),
    );
  }
}
