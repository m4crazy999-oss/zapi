import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../../theme/app_colors.dart';
import '../../utils/date_formatter.dart';
import '../../utils/zapi_toast.dart';
import 'camera_models.dart';

class CameraCircleGlassButton extends StatelessWidget {
  const CameraCircleGlassButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.44),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

class CameraGalleryStripTile extends StatelessWidget {
  const CameraGalleryStripTile({
    super.key,
    required this.asset,
    required this.thumbFuture,
    this.selectedOrder,
  });

  final AssetEntity asset;
  final Future<Uint8List?> thumbFuture;
  final int? selectedOrder;

  @override
  Widget build(BuildContext context) {
    final isVideo = asset.type == AssetType.video;
    final isSelected = selectedOrder != null;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: 68,
      height: 72,
      padding: EdgeInsets.all(isSelected ? 2 : 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: isSelected ? AppColors.emeraldBright : Colors.transparent,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(isSelected ? 10 : 12),
        child: Stack(
          fit: StackFit.expand,
          children: [
            FutureBuilder<Uint8List?>(
              future: thumbFuture,
              builder: (context, snap) {
                final bytes = snap.data;
                if (bytes == null) {
                  return const ColoredBox(color: Color(0xFF1F2937));
                }
                return Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                );
              },
            ),
            if (isVideo)
              Positioned(
                left: 4,
                bottom: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.videocam_rounded,
                        size: 11,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        DateFormatter.formatDuration(
                          Duration(seconds: asset.duration),
                        ),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (isSelected)
              Positioned(
                top: 4,
                right: 4,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: const BoxDecoration(
                    color: AppColors.emerald,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '$selectedOrder',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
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

class CameraFullGallerySheet extends StatefulWidget {
  const CameraFullGallerySheet({
    super.key,
    required this.allowVideo,
    required this.maxPhotos,
    required this.initialSelectedIds,
  });

  final bool allowVideo;
  final int maxPhotos;
  final List<String> initialSelectedIds;

  @override
  State<CameraFullGallerySheet> createState() => _CameraFullGallerySheetState();
}

class _CameraFullGallerySheetState extends State<CameraFullGallerySheet> {
  List<AssetPathEntity> _albums = const [];
  AssetPathEntity? _selectedAlbum;
  List<AssetEntity> _assets = const [];
  final List<AssetEntity> _picked = [];
  final Map<String, Uint8List> _thumbs = {};
  bool _loading = true;
  bool _exporting = false;
  bool _appliedInitialSelection = false;

  @override
  void initState() {
    super.initState();
    _loadAlbums();
  }

  Future<void> _loadAlbums() async {
    setState(() => _loading = true);
    try {
      final albums = await PhotoManager.getAssetPathList(
        type: widget.allowVideo ? RequestType.common : RequestType.image,
        hasAll: true,
      );
      if (!mounted) return;
      _albums = albums;
      if (albums.isNotEmpty) {
        await _selectAlbum(albums.first);
      } else {
        setState(() => _loading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _selectAlbum(AssetPathEntity album) async {
    setState(() {
      _selectedAlbum = album;
      _loading = true;
    });
    try {
      final list = await album.getAssetListPaged(page: 0, size: 120);
      if (!mounted) return;
      if (!_appliedInitialSelection) {
        _appliedInitialSelection = true;
        if (widget.initialSelectedIds.isNotEmpty && widget.maxPhotos > 1) {
          final byId = {for (final asset in list) asset.id: asset};
          for (final id in widget.initialSelectedIds) {
            final match = byId[id];
            if (match != null &&
                match.type != AssetType.video &&
                !_picked.any((a) => a.id == match.id) &&
                _picked.length < widget.maxPhotos) {
              _picked.add(match);
            }
          }
        }
      }
      setState(() {
        _assets = list;
      });
    } catch (_) {
      if (mounted) {
        ZapiToast.showError(
          context,
          'Não foi possível carregar este álbum da galeria.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<Uint8List?> _thumb(AssetEntity asset) async {
    final cached = _thumbs[asset.id];
    if (cached != null) return cached;
    final data = await asset.thumbnailDataWithSize(
      const ThumbnailSize.square(220),
      quality: 78,
    );
    if (data != null) {
      if (_thumbs.length > 200) _thumbs.clear();
      _thumbs[asset.id] = data;
    }
    return data;
  }

  Future<void> _onTapAsset(AssetEntity asset) async {
    if (_exporting) return;
    if (asset.type == AssetType.video) {
      if (_picked.isNotEmpty) {
        ZapiToast.showInfo(context, 'Vídeos são enviados um de cada vez.');
        return;
      }
      setState(() => _exporting = true);
      try {
        final file = await asset.file;
        if (!mounted || file == null) return;
        Navigator.pop(
          context,
          ZapiCapturedMedia(
            kind: ZapiCapturedMediaKind.video,
            paths: [file.path],
          ),
        );
      } finally {
        if (mounted) setState(() => _exporting = false);
      }
      return;
    }

    if (widget.maxPhotos <= 1) {
      setState(() => _exporting = true);
      try {
        final file = await asset.file;
        if (!mounted || file == null) return;
        Navigator.pop(
          context,
          ZapiCapturedMedia(
            kind: ZapiCapturedMediaKind.photos,
            paths: [file.path],
          ),
        );
      } finally {
        if (mounted) setState(() => _exporting = false);
      }
      return;
    }

    setState(() {
      final idx = _picked.indexWhere((a) => a.id == asset.id);
      if (idx >= 0) {
        _picked.removeAt(idx);
      } else if (_picked.length < widget.maxPhotos) {
        _picked.add(asset);
      } else {
        ZapiToast.showInfo(
          context,
          'Você pode selecionar até ${widget.maxPhotos} fotos.',
        );
      }
    });
  }

  Future<void> _confirmPicked() async {
    if (_picked.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      final paths = <String>[];
      for (final asset in _picked) {
        final f = await asset.file;
        if (f != null && await f.exists()) {
          paths.add(f.path);
        }
      }
      if (!mounted || paths.isEmpty) return;
      Navigator.pop(
        context,
        ZapiCapturedMedia(
          kind: ZapiCapturedMediaKind.photos,
          paths: paths,
        ),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
                Expanded(
                  child: _albums.isEmpty
                      ? const Text(
                          'Galeria',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        )
                      : DropdownButtonHideUnderline(
                          child: DropdownButton<AssetPathEntity>(
                            value: _selectedAlbum,
                            dropdownColor: AppColors.darkSurface,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                            items: _albums
                                .map(
                                  (a) => DropdownMenuItem(
                                    value: a,
                                    child: Text(a.name),
                                  ),
                                )
                                .toList(),
                            onChanged: (next) {
                              if (next != null) _selectAlbum(next);
                            },
                          ),
                        ),
                ),
                if (_picked.isNotEmpty)
                  FilledButton(
                    onPressed: _exporting ? null : _confirmPicked,
                    child: Text('Avançar (${_picked.length})'),
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: Colors.white12),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  )
                : _assets.isEmpty
                    ? const Center(
                        child: Text(
                          'Nenhuma mídia encontrada neste álbum.',
                          style: TextStyle(color: Colors.white70),
                        ),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.all(6),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 4,
                          mainAxisSpacing: 4,
                        ),
                        itemCount: _assets.length,
                        itemBuilder: (context, idx) {
                          final asset = _assets[idx];
                          final order =
                              _picked.indexWhere((a) => a.id == asset.id);
                          return GestureDetector(
                            onTap: () => _onTapAsset(asset),
                            child: CameraGalleryStripTile(
                              asset: asset,
                              thumbFuture: _thumb(asset),
                              selectedOrder: order >= 0 ? order + 1 : null,
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
