import 'package:flutter/material.dart';

import '../../../features/stickers/data/unicode_emoji_data.dart';
import '../../../features/stickers/domain/zapi_sticker.dart';
import '../../../features/stickers/presentation/widgets/zapi_sticker_image.dart';
import '../../theme/app_colors.dart';

class EditorStickerChoice {
  const EditorStickerChoice.emoji(this.emoji) : sticker = null;
  const EditorStickerChoice.sticker(this.sticker) : emoji = null;

  final String? emoji;
  final ZapiSticker? sticker;
}

class EditorStickerSheet extends StatefulWidget {
  const EditorStickerSheet({super.key, required this.customStickers});

  final List<ZapiSticker> customStickers;

  @override
  State<EditorStickerSheet> createState() => _EditorStickerSheetState();
}

class _EditorStickerSheetState extends State<EditorStickerSheet> {
  int _tab = 0;
  int _catIdx = 0;
  String? _skinTone;
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final cats = UnicodeEmojiCatalog.categories;
    final query = _search.trim().toLowerCase();
    final filteredEmojis = query.isEmpty
        ? cats[_catIdx].items
        : cats
            .expand((c) => c.items)
            .where((e) => e.keywords.toLowerCase().contains(query))
            .toList();

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.62,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      backgroundColor: AppColors.darkSurfaceAlt,
                      foregroundColor: Colors.white70,
                      selectedBackgroundColor: AppColors.emerald,
                      selectedForegroundColor: Colors.white,
                      side: BorderSide.none,
                    ),
                    segments: const [
                      ButtonSegment(
                        value: 0,
                        icon: Icon(
                          Icons.sentiment_satisfied_alt_rounded,
                          size: 17,
                        ),
                        label: Text('Emojis'),
                      ),
                      ButtonSegment(
                        value: 1,
                        icon: Icon(Icons.sticky_note_2_rounded, size: 17),
                        label: Text('Figurinhas'),
                      ),
                    ],
                    selected: {_tab},
                    onSelectionChanged: (s) => setState(() => _tab = s.first),
                  ),
                ),
              ],
            ),
          ),
          if (_tab == 0) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _search = v),
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Buscar emoji...',
                        hintStyle: const TextStyle(color: Colors.white54),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: Colors.white54,
                        ),
                        isDense: true,
                        filled: true,
                        fillColor: AppColors.darkSurfaceAlt,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  PopupMenuButton<String?>(
                    tooltip: 'Tom de pele',
                    onSelected: (tone) => setState(() => _skinTone = tone),
                    itemBuilder: (_) => [
                      for (final t in UnicodeEmojiCatalog.skinTones)
                        PopupMenuItem<String?>(
                          value: t.modifier,
                          child: Row(
                            children: [
                              Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: t.swatch,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(t.label),
                            ],
                          ),
                        ),
                    ],
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: UnicodeEmojiCatalog.skinTones
                            .firstWhere(
                              (t) => t.modifier == _skinTone,
                              orElse: () => UnicodeEmojiCatalog.skinTones.first,
                            )
                            .swatch,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (query.isEmpty)
              SizedBox(
                height: 44,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  itemCount: cats.length,
                  itemBuilder: (_, idx) {
                    final selected = idx == _catIdx;
                    return IconButton(
                      tooltip: cats[idx].title,
                      onPressed: () => setState(() => _catIdx = idx),
                      icon: Icon(
                        cats[idx].icon,
                        color: selected
                            ? AppColors.emeraldBright
                            : Colors.white54,
                      ),
                    );
                  },
                ),
              ),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.all(12),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                itemCount: filteredEmojis.length,
                itemBuilder: (_, idx) {
                  final entry = filteredEmojis[idx];
                  final glyph = UnicodeEmojiCatalog.applySkinTone(
                    entry.emoji,
                    _skinTone,
                    supportsSkinTone: entry.supportsSkinTone,
                  );
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => Navigator.pop(
                      context,
                      EditorStickerChoice.emoji(glyph),
                    ),
                    child: Center(
                      child: Text(glyph, style: const TextStyle(fontSize: 28)),
                    ),
                  );
                },
              ),
            ),
          ] else ...[
            Expanded(
              child: widget.customStickers.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Você ainda não criou figurinhas. Crie suas próprias figurinhas na conversa para usar por cima das fotos.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(14),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                      ),
                      itemCount: widget.customStickers.length,
                      itemBuilder: (_, idx) {
                        final sticker = widget.customStickers[idx];
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => Navigator.pop(
                            context,
                            EditorStickerChoice.sticker(sticker),
                          ),
                          child: ZapiStickerImage(
                            dataBase64: sticker.dataBase64,
                            mimeType: sticker.mimeType ?? 'image/webp',
                            size: 72,
                          ),
                        );
                      },
                    ),
            ),
          ],
        ],
      ),
    );
  }
}
