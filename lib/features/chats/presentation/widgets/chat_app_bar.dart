import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/zapi_avatar.dart';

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

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final secondaryText = AppColors.textSecondary(context);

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
              borderRadius: BorderRadius.circular(AppRadii.field),
              onTap: onOpenProfile,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: AppSpacing.xs,
                  horizontal: AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    ZapiAvatar(
                      displayName: peerName,
                      photoBase64: peerPhotoBase64,
                      photoUrl: peerPhoto,
                      radius: 20,
                    ),
                    const SizedBox(width: AppSpacing.md),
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
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (statusLabel != null)
                            Text(
                              statusLabel!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w400,
                                color: highlightStatus
                                    ? AppColors.emerald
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
        if (!isSearching)
          IconButton(
            tooltip: 'Buscar na conversa',
            icon: const Icon(Icons.search_rounded),
            onPressed: onToggleSearch,
          ),
      ],
    );
  }
}
