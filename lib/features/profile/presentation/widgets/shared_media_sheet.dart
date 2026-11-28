import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/services/media_cache_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/date_formatter.dart';
import '../../../chats/domain/chat_message.dart';

class SharedMediaThumbTile extends ConsumerStatefulWidget {
  const SharedMediaThumbTile({
    super.key,
    required this.message,
    required this.size,
    required this.onTap,
  });

  final ChatMessage message;
  final double size;
  final VoidCallback onTap;

  @override
  ConsumerState<SharedMediaThumbTile> createState() =>
      _SharedMediaThumbTileState();
}

class _SharedMediaThumbTileState extends ConsumerState<SharedMediaThumbTile> {
  Uint8List? _thumbBytes;
  File? _cachedFile;

  @override
  void initState() {
    super.initState();
    _resolvePreview();
  }

  @override
  void didUpdateWidget(covariant SharedMediaThumbTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.id != widget.message.id ||
        oldWidget.message.thumbnailBase64 != widget.message.thumbnailBase64 ||
        oldWidget.message.localMediaPath != widget.message.localMediaPath) {
      _resolvePreview();
    }
  }

  Uint8List? _decodeBase64Safe(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    try {
      var clean = trimmed.contains(',') ? trimmed.split(',').last : trimmed;
      clean = clean.replaceAll(RegExp(r'\s+'), '');
      if (clean.isEmpty) return null;
      final mod = clean.length % 4;
      if (mod != 0) {
        clean = clean.padRight(clean.length + (4 - mod), '=');
      }
      final bytes = base64Decode(clean);
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    }
  }

  void _resolvePreview() {
    _thumbBytes = _decodeBase64Safe(widget.message.thumbnailBase64);
    _cachedFile = null;
    if (_thumbBytes == null && widget.message.isImage) {
      _loadCachedImageFallback();
    }
  }

  Future<void> _loadCachedImageFallback() async {
    final msg = widget.message;
    if (msg.localMediaPath != null && msg.localMediaPath!.isNotEmpty) {
      final f = File(msg.localMediaPath!);
      if (await f.exists() && await f.length() > 0) {
        if (mounted) setState(() => _cachedFile = f);
        return;
      }
    }

    if (msg.chatId.isNotEmpty &&
        msg.mediaId != null &&
        msg.mediaId!.isNotEmpty) {
      final cached =
          await ref.read(mediaCacheServiceProvider).getCachedChatMediaIfExists(
                chatId: msg.chatId,
                mediaId: msg.mediaId!,
                mimeType: msg.mimeType,
              );
      if (cached != null && mounted) {
        setState(() => _cachedFile = cached);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final thumbBytes = _thumbBytes;
    final cachedFile = _cachedFile;
    final message = widget.message;
    final borderColor = AppColors.border(context);

    return InkWell(
      onTap: widget.onTap,
      borderRadius: BorderRadius.circular(AppRadii.field),
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: AppColors.surface2(context),
          borderRadius: BorderRadius.circular(AppRadii.field),
          border: Border.all(color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (thumbBytes != null)
              Image.memory(
                thumbBytes,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => _FallbackThumbIcon(
                  isVideo: message.isVideo,
                ),
              )
            else if (cachedFile != null)
              Image.file(
                cachedFile,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _FallbackThumbIcon(
                  isVideo: message.isVideo,
                ),
              )
            else
              _FallbackThumbIcon(isVideo: message.isVideo),
            if (message.isVideo)
              const Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FallbackThumbIcon extends StatelessWidget {
  const _FallbackThumbIcon({required this.isVideo});

  final bool isVideo;

  @override
  Widget build(BuildContext context) {
    return Icon(
      isVideo ? Icons.videocam_rounded : Icons.image_rounded,
      color: AppColors.textSecondary(context),
    );
  }
}

class SharedMediaSheet extends StatefulWidget {
  const SharedMediaSheet({
    super.key,
    required this.mediaItems,
    required this.fileItems,
    required this.linkItems,
    required this.initialTab,
    required this.onOpenMedia,
    required this.onCopyLink,
  });

  final List<ChatMessage> mediaItems;
  final List<ChatMessage> fileItems;
  final List<({String url, ChatMessage message})> linkItems;
  final int initialTab;
  final Future<void> Function(ChatMessage msg) onOpenMedia;
  final Future<void> Function(String url) onCopyLink;

  @override
  State<SharedMediaSheet> createState() => _SharedMediaSheetState();
}

class _SharedMediaSheetState extends State<SharedMediaSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late int _activeTab;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab.clamp(0, 2);
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: _activeTab,
    )..addListener(() {
        if (!_tabController.indexIsChanging &&
            _activeTab != _tabController.index) {
          setState(() => _activeTab = _tabController.index);
        }
      });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String _formatBytes(int? bytes) {
    if (bytes == null || bytes <= 0) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Widget _buildActiveTab(ScrollController scrollController) {
    final borderColor = AppColors.border(context);

    if (_activeTab == 0) {
      if (widget.mediaItems.isEmpty) {
        return ListView(
          controller: scrollController,
          children: const [
            SizedBox(height: 120),
            Center(child: Text('Nenhuma foto ou vídeo ainda.')),
          ],
        );
      }
      return GridView.builder(
        controller: scrollController,
        padding: const EdgeInsets.all(AppSpacing.lg),
        itemCount: widget.mediaItems.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: AppSpacing.sm,
          mainAxisSpacing: AppSpacing.sm,
        ),
        itemBuilder: (context, index) {
          final msg = widget.mediaItems[index];
          return SharedMediaThumbTile(
            message: msg,
            size: double.infinity,
            onTap: () => widget.onOpenMedia(msg),
          );
        },
      );
    }

    if (_activeTab == 1) {
      if (widget.fileItems.isEmpty) {
        return ListView(
          controller: scrollController,
          children: const [
            SizedBox(height: 120),
            Center(child: Text('Nenhum arquivo ainda.')),
          ],
        );
      }
      return ListView.separated(
        controller: scrollController,
        padding: const EdgeInsets.all(AppSpacing.lg),
        itemCount: widget.fileItems.length,
        separatorBuilder: (_, __) => Divider(height: 1, color: borderColor),
        itemBuilder: (context, index) {
          final msg = widget.fileItems[index];
          final sizeLabel = _formatBytes(msg.sizeBytes);
          final timeLabel = DateFormatter.formatTime(msg.effectiveTime);
          return ListTile(
            leading: CircleAvatar(
              backgroundColor: AppColors.surface2(context),
              child: Icon(
                Icons.insert_drive_file_rounded,
                color: AppColors.textPrimary(context),
              ),
            ),
            title: Text(
              msg.fileName ?? 'Arquivo',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              sizeLabel.isNotEmpty ? '$sizeLabel • $timeLabel' : timeLabel,
            ),
            trailing: const Icon(Icons.open_in_new_rounded),
            onTap: () => widget.onOpenMedia(msg),
          );
        },
      );
    }

    if (widget.linkItems.isEmpty) {
      return ListView(
        controller: scrollController,
        children: const [
          SizedBox(height: 120),
          Center(child: Text('Nenhum link encontrado.')),
        ],
      );
    }
    return ListView.separated(
      controller: scrollController,
      padding: const EdgeInsets.all(AppSpacing.lg),
      itemCount: widget.linkItems.length,
      separatorBuilder: (_, __) => Divider(height: 1, color: borderColor),
      itemBuilder: (context, index) {
        final entry = widget.linkItems[index];
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: AppColors.surface2(context),
            child: Icon(
              Icons.link_rounded,
              color: AppColors.textPrimary(context),
            ),
          ),
          title: Text(
            entry.url,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            DateFormatter.formatTime(entry.message.effectiveTime),
          ),
          trailing: IconButton(
            icon: const Icon(Icons.copy_rounded),
            tooltip: 'Copiar link',
            onPressed: () => widget.onCopyLink(entry.url),
          ),
          onTap: () => widget.onCopyLink(entry.url),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      builder: (context, scrollController) {
        return Column(
          children: [
            TabBar(
              controller: _tabController,
              onTap: (index) {
                if (_activeTab != index) {
                  setState(() => _activeTab = index);
                }
              },
              tabs: const [
                Tab(text: 'Mídias'),
                Tab(text: 'Arquivos'),
                Tab(text: 'Links'),
              ],
            ),
            Expanded(
              child: _buildActiveTab(scrollController),
            ),
          ],
        );
      },
    );
  }
}
