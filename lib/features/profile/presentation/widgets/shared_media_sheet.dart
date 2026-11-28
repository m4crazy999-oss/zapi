import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/utils/date_formatter.dart';
import '../../../chats/domain/chat_message.dart';

class SharedMediaThumbTile extends StatefulWidget {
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
  State<SharedMediaThumbTile> createState() => _SharedMediaThumbTileState();
}

class _SharedMediaThumbTileState extends State<SharedMediaThumbTile> {
  Uint8List? _thumbBytes;

  @override
  void initState() {
    super.initState();
    _decodeThumb();
  }

  @override
  void didUpdateWidget(covariant SharedMediaThumbTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.thumbnailBase64 != widget.message.thumbnailBase64) {
      _decodeThumb();
    }
  }

  void _decodeThumb() {
    final rawThumb = widget.message.thumbnailBase64?.trim();
    if (rawThumb == null || rawThumb.isEmpty) {
      _thumbBytes = null;
      return;
    }
    try {
      _thumbBytes = base64Decode(
        rawThumb.contains(',') ? rawThumb.split(',').last : rawThumb,
      );
    } catch (_) {
      _thumbBytes = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final thumbBytes = _thumbBytes;
    final message = widget.message;

    return InkWell(
      onTap: widget.onTap,
      borderRadius: BorderRadius.circular(12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: widget.size,
          height: widget.size,
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (thumbBytes != null)
                Image.memory(
                  thumbBytes,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                )
              else
                Icon(
                  message.isVideo
                      ? Icons.videocam_rounded
                      : Icons.image_rounded,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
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
      ),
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
        padding: const EdgeInsets.all(14),
        itemCount: widget.mediaItems.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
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
        padding: const EdgeInsets.all(14),
        itemCount: widget.fileItems.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final msg = widget.fileItems[index];
          final sizeLabel = _formatBytes(msg.sizeBytes);
          final timeLabel = DateFormatter.formatTime(msg.effectiveTime);
          return ListTile(
            leading: const CircleAvatar(
              child: Icon(Icons.insert_drive_file_rounded),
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
      padding: const EdgeInsets.all(14),
      itemCount: widget.linkItems.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final entry = widget.linkItems[index];
        return ListTile(
          leading: const CircleAvatar(
            child: Icon(Icons.link_rounded),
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
