import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/zapi_avatar.dart';

enum ChatHeaderAction {
  summarize,
  suggestReply,
  createPoll,
  toggleViewOnce,
}

class ChatAppBar extends StatelessWidget implements PreferredSizeWidget {
  const ChatAppBar({
    super.key,
    required this.isSearching,
    required this.searchController,
    required this.searchQuery,
    required this.onToggleSearch,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onOpenProfile,
    required this.peerName,
    required this.peerPhotoBase64,
    required this.peerPhoto,
    required this.statusLabel,
    required this.highlightStatus,
    required this.onHeaderAction,
    this.isViewOnceActive = false,
  });

  final bool isSearching;
  final TextEditingController searchController;
  final String searchQuery;
  final VoidCallback onToggleSearch;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final VoidCallback onOpenProfile;
  final String peerName;
  final String? peerPhotoBase64;
  final String? peerPhoto;
  final String? statusLabel;
  final bool highlightStatus;
  final ValueChanged<ChatHeaderAction> onHeaderAction;
  final bool isViewOnceActive;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondaryText =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    return AppBar(
      titleSpacing: isSearching ? null : 0,
      leading: isSearching
          ? IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: onToggleSearch,
            )
          : null,
      title: isSearching
          ? TextField(
              controller: searchController,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Buscar nesta conversa...',
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: EdgeInsets.zero,
                suffixIcon: searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: onClearSearch,
                      )
                    : null,
              ),
            )
          : InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onOpenProfile,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                child: Row(
                  children: [
                    ZapiAvatar(
                      displayName: peerName,
                      photoBase64: peerPhotoBase64,
                      photoUrl: peerPhoto,
                      radius: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            peerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (statusLabel != null)
                            Text(
                              statusLabel!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: highlightStatus
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: highlightStatus
                                    ? (isDark
                                        ? AppColors.emeraldBright
                                        : AppColors.emeraldDark)
                                    : secondaryText,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
      actions: [
        if (!isSearching) ...[
          PopupMenuButton<ChatHeaderAction>(
            tooltip: 'Recursos inteligentes & Zapinho',
            icon: const Icon(Icons.auto_awesome_rounded),
            onSelected: onHeaderAction,
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: ChatHeaderAction.summarize,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.summarize_rounded, color: AppColors.emerald),
                  title: Text('Resumir conversa'),
                ),
              ),
              const PopupMenuItem(
                value: ChatHeaderAction.suggestReply,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.quickreply_rounded, color: AppColors.emerald),
                  title: Text('Sugerir resposta'),
                ),
              ),
              const PopupMenuItem(
                value: ChatHeaderAction.createPoll,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.poll_rounded, color: AppColors.emerald),
                  title: Text('Criar enquete'),
                ),
              ),
              PopupMenuItem(
                value: ChatHeaderAction.toggleViewOnce,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    isViewOnceActive
                        ? Icons.visibility_rounded
                        : Icons.looks_one_rounded,
                    color: AppColors.emerald,
                  ),
                  title: Text(
                    isViewOnceActive
                        ? 'Desativar modo secreta'
                        : 'Mensagem secreta (1x)',
                  ),
                ),
              ),
            ],
          ),
          IconButton(
            tooltip: 'Buscar na conversa',
            icon: const Icon(Icons.search_rounded),
            onPressed: onToggleSearch,
          ),
        ],
      ],
    );
  }
}
