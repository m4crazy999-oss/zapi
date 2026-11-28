import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../utils/rich_text_parser.dart';
import '../utils/zapi_toast.dart';

/// Renderiza texto enriquecido estilo Discord/Telegram com **negrito**, _itálico_,
/// `código`, ~~tachado~~, ||spoiler clicável||, links copiáveis e destaque de busca.
class RichMessageText extends StatefulWidget {
  const RichMessageText({
    super.key,
    required this.text,
    required this.baseStyle,
    required this.isDark,
    this.highlightQuery = '',
    this.selectable = false,
  });

  final String text;
  final TextStyle baseStyle;
  final bool isDark;
  final String highlightQuery;
  final bool selectable;

  @override
  State<RichMessageText> createState() => _RichMessageTextState();
}

class _RichMessageTextState extends State<RichMessageText> {
  final Set<int> _revealedSpoilers = {};
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void didUpdateWidget(covariant RichMessageText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _revealedSpoilers.clear();
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  TapGestureRecognizer _registerTap(VoidCallback onTap) {
    final recognizer = TapGestureRecognizer()..onTap = onTap;
    _recognizers.add(recognizer);
    return recognizer;
  }

  List<InlineSpan> _buildHighlightedRuns({
    required String content,
    required TextStyle style,
    GestureRecognizer? recognizer,
  }) {
    final query = widget.highlightQuery.trim();
    if (query.isEmpty) {
      return [
        TextSpan(
          text: content,
          style: style,
          recognizer: recognizer,
        ),
      ];
    }

    final lowerContent = content.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final spans = <InlineSpan>[];
    var start = 0;

    while (start < content.length) {
      final idx = lowerContent.indexOf(lowerQuery, start);
      if (idx < 0) {
        spans.add(
          TextSpan(
            text: content.substring(start),
            style: style,
            recognizer: recognizer,
          ),
        );
        break;
      }
      if (idx > start) {
        spans.add(
          TextSpan(
            text: content.substring(start, idx),
            style: style,
            recognizer: recognizer,
          ),
        );
      }
      spans.add(
        TextSpan(
          text: content.substring(idx, idx + query.length),
          recognizer: recognizer,
          style: style.copyWith(
            backgroundColor: widget.isDark
                ? const Color(0xFFFACC15).withValues(alpha: 0.38)
                : const Color(0xFFFEF08A),
            color: widget.isDark ? Colors.white : AppColors.lightTextPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
      start = idx + query.length;
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();

    final tokens = RichTextParser.parse(widget.text);
    final baseColor = widget.baseStyle.color ??
        (widget.isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary);
    final baseFontSize = widget.baseStyle.fontSize ?? 15.0;
    final linkColor =
        widget.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    final codeBg = widget.isDark
        ? Colors.black.withValues(alpha: 0.34)
        : Colors.black.withValues(alpha: 0.07);
    final spoilerHiddenBg =
        widget.isDark ? const Color(0xFF273742) : const Color(0xFFD2DBD6);
    final spoilerRevealedBg = widget.isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);

    final spans = <InlineSpan>[];
    for (var i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      switch (token.kind) {
        case RichTokenKind.plain:
          spans.addAll(
            _buildHighlightedRuns(
              content: token.text,
              style: widget.baseStyle,
            ),
          );
        case RichTokenKind.bold:
          spans.addAll(
            _buildHighlightedRuns(
              content: token.text,
              style: widget.baseStyle.copyWith(fontWeight: FontWeight.w700),
            ),
          );
        case RichTokenKind.italic:
          spans.addAll(
            _buildHighlightedRuns(
              content: token.text,
              style: widget.baseStyle.copyWith(fontStyle: FontStyle.italic),
            ),
          );
        case RichTokenKind.strikethrough:
          spans.addAll(
            _buildHighlightedRuns(
              content: token.text,
              style: widget.baseStyle.copyWith(
                decoration: TextDecoration.lineThrough,
                color: baseColor.withValues(alpha: 0.72),
              ),
            ),
          );
        case RichTokenKind.code:
          if (widget.selectable) {
            spans.addAll(
              _buildHighlightedRuns(
                content: token.text,
                style: widget.baseStyle.copyWith(
                  fontFamily: 'monospace',
                  fontSize: (baseFontSize - 1.2).clamp(11.5, 16.0),
                  backgroundColor: codeBg,
                ),
              ),
            );
          } else {
            spans.add(
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: codeBg,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    token.text,
                    style: widget.baseStyle.copyWith(
                      fontFamily: 'monospace',
                      fontSize: (baseFontSize - 1.2).clamp(11.5, 16.0),
                    ),
                  ),
                ),
              ),
            );
          }
        case RichTokenKind.spoiler:
          final revealed = _revealedSpoilers.contains(i);
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: GestureDetector(
                onTap: () {
                  unawaited(HapticFeedback.selectionClick());
                  setState(() {
                    if (revealed) {
                      _revealedSpoilers.remove(i);
                    } else {
                      _revealedSpoilers.add(i);
                    }
                  });
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: revealed ? spoilerRevealedBg : spoilerHiddenBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    token.text,
                    style: widget.baseStyle.copyWith(
                      color: revealed ? baseColor : Colors.transparent,
                    ),
                  ),
                ),
              ),
            ),
          );
        case RichTokenKind.link:
          final url = token.url ?? token.text;
          final tap = _registerTap(() async {
            await Clipboard.setData(ClipboardData(text: url));
            unawaited(HapticFeedback.selectionClick());
            if (!context.mounted) return;
            ZapiToast.showInfo(
              context,
              'Link copiado para a área de transferência.',
              bottomOffset: 80,
            );
          });
          spans.addAll(
            _buildHighlightedRuns(
              content: token.text,
              style: widget.baseStyle.copyWith(
                color: linkColor,
                decoration: TextDecoration.underline,
                decorationColor: linkColor,
              ),
              recognizer: tap,
            ),
          );
      }
    }

    final rootSpan = TextSpan(style: widget.baseStyle, children: spans);
    if (widget.selectable) {
      return SelectableText.rich(rootSpan);
    }
    return Text.rich(rootSpan);
  }
}
