import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

enum ZapiMascotMood {
  happy,
  waiting,
  speaking,
  resting,
  excited,
}

/// Mascote oficial do Zapi em formato de balão de conversa com perninha à esquerda,
/// dois tons chapados de esmeralda, olhos ovais expressivos, boca curva e "Z" sutil.
class ZapiMascot extends StatefulWidget {
  const ZapiMascot({
    super.key,
    this.mood = ZapiMascotMood.happy,
    this.size = 112,
    this.animate = true,
    this.onTap,
  });

  final ZapiMascotMood mood;
  final double size;
  final bool animate;
  final VoidCallback? onTap;

  @override
  State<ZapiMascot> createState() => _ZapiMascotState();
}

class _ZapiMascotState extends State<ZapiMascot>
    with TickerProviderStateMixin {
  AnimationController? _breatheController;
  AnimationController? _blinkController;
  AnimationController? _entranceController;
  AnimationController? _tapController;

  Timer? _blinkTimer;
  Timer? _gazeResetTimer;
  Offset _gazeTarget = Offset.zero;

  static const Color _bodyGreen = Color(0xFF00A884);
  static const Color _shadowGreen = Color(0xFF00876A);

  bool get _reduceMotion =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  Duration get _breatheDuration => widget.mood == ZapiMascotMood.resting
      ? const Duration(milliseconds: 5200)
      : const Duration(milliseconds: 3200);

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _tapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
    _blinkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncControllers();
  }

  @override
  void didUpdateWidget(covariant ZapiMascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mood != widget.mood || oldWidget.animate != widget.animate) {
      _syncControllers();
    }
  }

  void _syncControllers() {
    final shouldAnimate = widget.animate && !_reduceMotion;

    if (shouldAnimate) {
      if (_entranceController != null &&
          _entranceController!.status == AnimationStatus.dismissed) {
        _entranceController!.forward();
      }

      if (_breatheController == null) {
        _breatheController = AnimationController(
          vsync: this,
          duration: _breatheDuration,
        )..repeat();
      } else {
        if (_breatheController!.duration != _breatheDuration) {
          _breatheController!.duration = _breatheDuration;
        }
        if (!_breatheController!.isAnimating) {
          _breatheController!.repeat();
        }
      }

      if (widget.mood != ZapiMascotMood.resting) {
        _scheduleNextBlink();
      } else {
        _blinkTimer?.cancel();
      }
    } else {
      _entranceController?.value = 1.0;
      _breatheController?.stop();
      _blinkTimer?.cancel();
    }
  }

  void _scheduleNextBlink() {
    if (_blinkTimer?.isActive ?? false) return;
    _blinkTimer = Timer(const Duration(milliseconds: 3600), () async {
      if (!mounted || !widget.animate || _reduceMotion) return;
      if (widget.mood != ZapiMascotMood.resting && _blinkController != null) {
        try {
          await _blinkController!.forward();
          if (!mounted) return;
          await _blinkController!.reverse();
        } catch (_) {}
      }
      if (mounted && widget.animate && !_reduceMotion) {
        _scheduleNextBlink();
      }
    });
  }

  void _updateGaze(Offset localPosition) {
    final center = Offset(widget.size / 2, widget.size * 0.44);
    final delta = localPosition - center;
    final maxOffset = widget.size * 0.35;
    final nx = (delta.dx / maxOffset).clamp(-1.0, 1.0);
    final ny = (delta.dy / maxOffset).clamp(-1.0, 1.0);
    setState(() {
      _gazeTarget = Offset(nx, ny);
    });
    _gazeResetTimer?.cancel();
    _gazeResetTimer = Timer(const Duration(seconds: 1), () {
      if (mounted) {
        setState(() => _gazeTarget = Offset.zero);
      }
    });
  }

  void _handleTap() {
    unawaited(HapticFeedback.selectionClick());
    if (!_reduceMotion) {
      _tapController?.forward(from: 0);
    }
    widget.onTap?.call();
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _gazeResetTimer?.cancel();
    _breatheController?.dispose();
    _blinkController?.dispose();
    _entranceController?.dispose();
    _tapController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = _reduceMotion;
    final animationListenable = Listenable.merge([
      if (_breatheController != null) _breatheController!,
      if (_blinkController != null) _blinkController!,
      if (_entranceController != null) _entranceController!,
      if (_tapController != null) _tapController!,
    ]);

    final child = RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: CustomPaint(
          isComplex: false,
          willChange: widget.animate && !reduce,
          painter: _ZapiSpeechBubbleMascotPainter(
            repaint: animationListenable,
            breatheValue: () => _breatheController?.value ?? 0.0,
            blinkValue: () => _blinkController?.value ?? 0.0,
            entranceValue: () =>
                reduce || !widget.animate ? 1.0 : (_entranceController?.value ?? 1.0),
            tapValue: () => _tapController?.value ?? 0.0,
            mood: widget.mood,
            gazeOffset: _gazeTarget,
            bodyColor: _bodyGreen,
            shadowColor: _shadowGreen,
          ),
        ),
      ),
    );

    return Listener(
      onPointerDown: (event) => _updateGaze(event.localPosition),
      onPointerMove: (event) => _updateGaze(event.localPosition),
      child: MouseRegion(
        onHover: (event) => _updateGaze(event.localPosition),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _handleTap,
          child: child,
        ),
      ),
    );
  }
}

class _ZapiSpeechBubbleMascotPainter extends CustomPainter {
  _ZapiSpeechBubbleMascotPainter({
    required Listenable repaint,
    required this.breatheValue,
    required this.blinkValue,
    required this.entranceValue,
    required this.tapValue,
    required this.mood,
    required this.gazeOffset,
    required this.bodyColor,
    required this.shadowColor,
  }) : super(repaint: repaint);

  final double Function() breatheValue;
  final double Function() blinkValue;
  final double Function() entranceValue;
  final double Function() tapValue;
  final ZapiMascotMood mood;
  final Offset gazeOffset;
  final Color bodyColor;
  final Color shadowColor;

  static const Color _ink = Color(0xFF14171A);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 140.0;
    final dx = (size.width - 140.0 * s) / 2;
    final dy = (size.height - 140.0 * s) / 2;

    final t = breatheValue();
    final rad = t * math.pi * 2;
    final entrance = Curves.easeOutBack.transform(entranceValue().clamp(0.0, 1.0));
    final dropOffsetY = (1.0 - entrance) * -24.0;
    final entranceAlpha = entranceValue().clamp(0.0, 1.0);

    // Respiração suave e saltito duplo em excited
    double floatY = math.sin(rad) * (mood == ZapiMascotMood.resting ? 1.4 : 2.6) * s;
    double scaleX = 1.0 + math.cos(rad) * 0.012;
    double scaleY = 1.0 - math.cos(rad) * 0.012;
    double tilt = -0.025 + math.sin(rad) * 0.014; // leve inclinação assimétrica natural

    if (mood == ZapiMascotMood.excited) {
      // Dois pulinhos seguidos + pausa
      final hop1 = _pulse(t, 0.06, 0.24);
      final hop2 = _pulse(t, 0.28, 0.44);
      final hop = math.max(hop1, hop2 * 0.78);
      floatY -= hop * 11.0 * s;
      scaleX -= hop * 0.05;
      scaleY += hop * 0.06;
      tilt = -0.02 + math.sin(rad * 2) * 0.03;
    } else if (mood == ZapiMascotMood.speaking) {
      floatY += math.sin(rad * 4) * 1.4 * s;
    }

    // Squash & rebound elástico ao tocar
    final tapT = tapValue();
    if (tapT > 0.0 && tapT < 1.0) {
      final squash = math.sin(tapT * math.pi * 2) * (1.0 - tapT);
      scaleX += squash * 0.14;
      scaleY -= squash * 0.14;
    }

    canvas.save();
    canvas.translate(dx, dy + dropOffsetY);
    if (entranceAlpha < 1.0) {
      canvas.saveLayer(
        Rect.fromLTWH(-12 * s, -30 * s, 164 * s, 180 * s),
        Paint()..color = Colors.white.withValues(alpha: entranceAlpha),
      );
    }

    canvas.translate(70 * s, 72 * s + floatY);
    canvas.rotate(tilt);
    canvas.scale(scaleX, scaleY);
    canvas.translate(-70 * s, -72 * s);

    // Forma principal: balão de conversa arredondado e levemente assimétrico com perninha à esquerda
    final bubblePath = Path()
      ..moveTo(69 * s, 20 * s)
      ..cubicTo(104 * s, 20 * s, 124 * s, 39 * s, 124 * s, 69 * s)
      ..cubicTo(124 * s, 98 * s, 102 * s, 114 * s, 70 * s, 114 * s)
      ..cubicTo(59 * s, 114 * s, 50 * s, 112.5 * s, 42 * s, 110 * s)
      ..lineTo(24 * s, 123 * s)
      ..cubicTo(20.5 * s, 125.2 * s, 17.5 * s, 122.4 * s, 19.2 * s, 118.6 * s)
      ..lineTo(26.5 * s, 100.5 * s)
      ..cubicTo(19.5 * s, 91.5 * s, 16 * s, 80.5 * s, 16 * s, 68 * s)
      ..cubicTo(16 * s, 39 * s, 36 * s, 20 * s, 69 * s, 20 * s)
      ..close();

    // Segundo tom plano de esmeralda na base/rabicho para profundidade sem gradiente
    canvas.save();
    canvas.clipPath(bubblePath);
    canvas.drawPath(bubblePath, Paint()..color = bodyColor);
    final baseShadowPath = Path()
      ..moveTo(14 * s, 96 * s)
      ..quadraticBezierTo(68 * s, 108 * s, 128 * s, 88 * s)
      ..lineTo(128 * s, 128 * s)
      ..lineTo(14 * s, 128 * s)
      ..close();
    canvas.drawPath(baseShadowPath, Paint()..color = shadowColor);
    canvas.restore();

    // "Z" sutil no canto superior direito do balão
    final zPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final zPath = Path()
      ..moveTo(96 * s, 33 * s)
      ..lineTo(106 * s, 33 * s)
      ..lineTo(96 * s, 43 * s)
      ..lineTo(106 * s, 43 * s);
    canvas.drawPath(zPath, zPaint);

    // Olhos ovais escuros com brilho especular branco
    final blink = blinkValue().clamp(0.0, 1.0);
    final eyeScaleY = (1.0 - blink * 0.88).clamp(0.12, 1.0);
    final look = Offset(
      (gazeOffset.dx * 2.2 + (mood == ZapiMascotMood.waiting ? math.sin(rad * 2) * 1.4 : 0)) * s,
      (gazeOffset.dy * 1.8 + (mood == ZapiMascotMood.waiting ? -0.8 : 0)) * s,
    );

    final inkStroke = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final inkFill = Paint()
      ..color = _ink
      ..style = PaintingStyle.fill;
    final specularPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    if (mood == ZapiMascotMood.resting) {
      final leftClosed = Path()
        ..moveTo(46 * s, 63 * s)
        ..quadraticBezierTo(53.5 * s, 67.5 * s, 61 * s, 63 * s);
      final rightClosed = Path()
        ..moveTo(77 * s, 62 * s)
        ..quadraticBezierTo(84.5 * s, 66.5 * s, 92 * s, 62 * s);
      canvas.drawPath(leftClosed, inkStroke);
      canvas.drawPath(rightClosed, inkStroke);
    } else if (mood == ZapiMascotMood.excited) {
      final leftArc = Path()
        ..moveTo(46 * s, 64 * s)
        ..quadraticBezierTo(53.5 * s, 54 * s, 61 * s, 64 * s);
      final rightArc = Path()
        ..moveTo(77 * s, 63 * s)
        ..quadraticBezierTo(84.5 * s, 53 * s, 92 * s, 63 * s);
      canvas.drawPath(leftArc, inkStroke);
      canvas.drawPath(rightArc, inkStroke);
    } else {
      _drawOvalEye(
        canvas: canvas,
        center: Offset(53.5 * s, 61 * s) + look,
        width: 11.4 * s,
        height: 14.8 * s,
        scaleY: eyeScaleY,
        fill: inkFill,
        specular: specularPaint,
        s: s,
      );
      _drawOvalEye(
        canvas: canvas,
        center: Offset(84.5 * s, 60 * s) + look,
        width: 10.6 * s, // leve assimetria intencional
        height: 14.2 * s,
        scaleY: eyeScaleY,
        fill: inkFill,
        specular: specularPaint,
        s: s,
      );
    }

    // Boca curva expressiva conforme humor
    if (mood == ZapiMascotMood.speaking) {
      final open = 0.55 + 0.45 * math.sin(rad * 6).abs();
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(69 * s, 80 * s),
          width: 12.5 * s,
          height: (8.5 * open + 2.5) * s,
        ),
        inkFill,
      );
    } else if (mood == ZapiMascotMood.waiting) {
      final waitingMouth = Path()
        ..moveTo(64 * s, 79.5 * s)
        ..quadraticBezierTo(69 * s, 78 * s, 74 * s, 79.5 * s);
      canvas.drawPath(waitingMouth, inkStroke);
    } else if (mood == ZapiMascotMood.resting) {
      final calmMouth = Path()
        ..moveTo(65 * s, 78.5 * s)
        ..quadraticBezierTo(69 * s, 81 * s, 73 * s, 78.5 * s);
      canvas.drawPath(calmMouth, inkStroke);
    } else if (mood == ZapiMascotMood.excited) {
      final excitedSmile = Path()
        ..moveTo(59 * s, 75.5 * s)
        ..quadraticBezierTo(69 * s, 88 * s, 79 * s, 75.5 * s)
        ..close();
      canvas.drawPath(excitedSmile, inkFill);
    } else {
      final smile = Path()
        ..moveTo(61 * s, 76.5 * s)
        ..quadraticBezierTo(69 * s, 84.5 * s, 77 * s, 76 * s);
      canvas.drawPath(smile, inkStroke);
    }

    if (entranceAlpha < 1.0) {
      canvas.restore();
    }
    canvas.restore();
  }

  void _drawOvalEye({
    required Canvas canvas,
    required Offset center,
    required double width,
    required double height,
    required double scaleY,
    required Paint fill,
    required Paint specular,
    required double s,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(1.0, scaleY);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: width, height: height),
      fill,
    );
    if (scaleY > 0.45) {
      canvas.drawCircle(Offset(-2.2 * s, -2.8 * s), 2.1 * s, specular);
    }
    canvas.restore();
  }

  double _pulse(double t, double start, double end) {
    if (t < start || t > end) return 0.0;
    return math.sin(((t - start) / (end - start)) * math.pi);
  }

  @override
  bool shouldRepaint(covariant _ZapiSpeechBubbleMascotPainter oldDelegate) {
    return oldDelegate.mood != mood ||
        oldDelegate.gazeOffset != gazeOffset ||
        oldDelegate.bodyColor != bodyColor ||
        oldDelegate.shadowColor != shadowColor;
  }
}

class ZapiSpeechBubble extends StatelessWidget {
  const ZapiSpeechBubble({
    super.key,
    required this.message,
    this.tailBottomCenter = true,
    this.maxWidth = 290,
  });

  final String message;
  final bool tailBottomCenter;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bubbleColor =
        isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor =
        isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textColor =
        isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            decoration: BoxDecoration(
              color: bubbleColor,
              borderRadius: BorderRadius.circular(AppRadii.card),
              border: Border.all(color: borderColor, width: 1),
            ),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(
                message,
                key: ValueKey(message),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  height: 1.38,
                  color: textColor,
                ),
              ),
            ),
          ),
          if (tailBottomCenter)
            CustomPaint(
              size: const Size(16, 8),
              painter: _BubbleTailPainter(
                color: bubbleColor,
                borderColor: borderColor,
              ),
            ),
        ],
      ),
    );
  }
}

class _BubbleTailPainter extends CustomPainter {
  const _BubbleTailPainter({
    required this.color,
    required this.borderColor,
  });

  final Color color;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, -1)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, -1)
      ..close();
    canvas.drawPath(path, Paint()..color = color);

    final edgePath = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0);
    canvas.drawPath(
      edgePath,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant _BubbleTailPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.borderColor != borderColor;
  }
}

class ZapiMascotWithBubble extends StatelessWidget {
  const ZapiMascotWithBubble({
    super.key,
    required this.message,
    this.mood = ZapiMascotMood.happy,
    this.mascotSize = 104,
    this.maxBubbleWidth = 280,
    this.onMascotTap,
  });

  final String message;
  final ZapiMascotMood mood;
  final double mascotSize;
  final double maxBubbleWidth;
  final VoidCallback? onMascotTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ZapiSpeechBubble(
          message: message,
          maxWidth: maxBubbleWidth,
        ),
        const SizedBox(height: AppSpacing.sm),
        ZapiMascot(
          mood: mood,
          size: mascotSize,
          onTap: onMascotTap,
        ),
      ],
    );
  }
}
