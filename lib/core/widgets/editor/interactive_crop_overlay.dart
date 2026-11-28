import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';

class EditorInteractiveCropOverlay extends StatelessWidget {
  const EditorInteractiveCropOverlay({
    super.key,
    required this.rect,
    required this.imageAspect,
    required this.fixedAspect,
    required this.onChanged,
  });

  final Rect rect; // normalizado 0..1
  final double imageAspect;
  final double? fixedAspect;
  final ValueChanged<Rect> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final pxRect = Rect.fromLTWH(
          rect.left * w,
          rect.top * h,
          rect.width * w,
          rect.height * h,
        );

        void moveCrop(DragUpdateDetails d) {
          final dx = d.delta.dx / w;
          final dy = d.delta.dy / h;
          final newLeft = (rect.left + dx).clamp(0.0, 1.0 - rect.width);
          final newTop = (rect.top + dy).clamp(0.0, 1.0 - rect.height);
          onChanged(Rect.fromLTWH(newLeft, newTop, rect.width, rect.height));
        }

        void dragCorner({
          required bool leftSide,
          required bool topSide,
          required DragUpdateDetails d,
        }) {
          final dx = d.delta.dx / w;
          final dy = d.delta.dy / h;
          var l = rect.left;
          var t = rect.top;
          var r = rect.right;
          var b = rect.bottom;

          if (leftSide) {
            l = (l + dx).clamp(0.0, r - 0.18);
          } else {
            r = (r + dx).clamp(l + 0.18, 1.0);
          }

          if (fixedAspect != null) {
            final normRatio = fixedAspect! / imageAspect;
            final newW = r - l;
            var newH = newW / normRatio;
            if (newH < 0.15) newH = 0.15;
            if (topSide) {
              t = (b - newH).clamp(0.0, b - 0.15);
            } else {
              b = (t + newH).clamp(t + 0.15, 1.0);
            }
          } else {
            if (topSide) {
              t = (t + dy).clamp(0.0, b - 0.15);
            } else {
              b = (b + dy).clamp(t + 0.15, 1.0);
            }
          }
          onChanged(Rect.fromLTRB(l, t, r, b));
        }

        return Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _CropMaskPainter(cropRect: pxRect),
              ),
            ),
            Positioned.fromRect(
              rect: pxRect,
              child: GestureDetector(
                onPanUpdate: moveCrop,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
            ),
            _CropHandle(
              left: pxRect.left - 14,
              top: pxRect.top - 14,
              onDrag: (d) => dragCorner(leftSide: true, topSide: true, d: d),
            ),
            _CropHandle(
              left: pxRect.right - 14,
              top: pxRect.top - 14,
              onDrag: (d) => dragCorner(leftSide: false, topSide: true, d: d),
            ),
            _CropHandle(
              left: pxRect.left - 14,
              top: pxRect.bottom - 14,
              onDrag: (d) => dragCorner(leftSide: true, topSide: false, d: d),
            ),
            _CropHandle(
              left: pxRect.right - 14,
              top: pxRect.bottom - 14,
              onDrag: (d) => dragCorner(leftSide: false, topSide: false, d: d),
            ),
          ],
        );
      },
    );
  }
}

class _CropHandle extends StatelessWidget {
  const _CropHandle({
    required this.left,
    required this.top,
    required this.onDrag,
  });

  final double left;
  final double top;
  final ValueChanged<DragUpdateDetails> onDrag;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left,
      top: top,
      child: GestureDetector(
        onPanUpdate: onDrag,
        child: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          child: Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: AppColors.emeraldBright,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
          ),
        ),
      ),
    );
  }
}

class _CropMaskPainter extends CustomPainter {
  const _CropMaskPainter({required this.cropRect});

  final Rect cropRect;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    final hole = Path()..addRect(cropRect);
    final masked = Path.combine(PathOperation.difference, full, hole);
    canvas.drawPath(masked, Paint()..color = Colors.black.withValues(alpha: 0.6));

    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.32)
      ..strokeWidth = 0.8;
    for (var i = 1; i <= 2; i++) {
      final x = cropRect.left + cropRect.width * (i / 3);
      final y = cropRect.top + cropRect.height * (i / 3);
      canvas.drawLine(
        Offset(x, cropRect.top),
        Offset(x, cropRect.bottom),
        gridPaint,
      );
      canvas.drawLine(
        Offset(cropRect.left, y),
        Offset(cropRect.right, y),
        gridPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CropMaskPainter oldDelegate) {
    return oldDelegate.cropRect != cropRect;
  }
}
