import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Capa do perfil com suporte a banner customizado em base64 ou
/// gradiente suave derivado automaticamente da foto do usuário.
class ProfileBanner extends StatefulWidget {
  const ProfileBanner({
    super.key,
    this.bannerBase64,
    this.fallbackPhotoBase64,
    this.fallbackSeed,
    this.height = 200,
    this.borderRadius,
    this.child,
  });

  final String? bannerBase64;
  final String? fallbackPhotoBase64;
  final String? fallbackSeed;
  final double height;
  final BorderRadius? borderRadius;
  final Widget? child;

  @override
  State<ProfileBanner> createState() => _ProfileBannerState();
}

class _ProfileBannerState extends State<ProfileBanner> {
  static final Map<String, List<Color>> _paletteCache = {};

  String? _cachedRaw;
  Uint8List? _cachedBytes;
  List<Color>? _derivedColors;

  @override
  void initState() {
    super.initState();
    _syncBytes();
    _resolveFallbackGradient();
  }

  @override
  void didUpdateWidget(covariant ProfileBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bannerBase64 != widget.bannerBase64) {
      _syncBytes();
    }
    if (oldWidget.fallbackPhotoBase64 != widget.fallbackPhotoBase64 ||
        oldWidget.fallbackSeed != widget.fallbackSeed ||
        oldWidget.bannerBase64 != widget.bannerBase64) {
      _resolveFallbackGradient();
    }
  }

  void _syncBytes() {
    final raw = widget.bannerBase64?.trim();
    if (raw == _cachedRaw) return;
    _cachedRaw = raw;
    if (raw == null || raw.isEmpty) {
      _cachedBytes = null;
      return;
    }
    try {
      final clean = raw.contains(',') ? raw.split(',').last : raw;
      _cachedBytes = base64Decode(clean.replaceAll(RegExp(r'\s+'), ''));
    } catch (_) {
      _cachedBytes = null;
    }
  }

  void _resolveFallbackGradient() {
    if (_cachedBytes != null && _cachedBytes!.isNotEmpty) return;

    final rawPhoto = widget.fallbackPhotoBase64?.trim();
    if (rawPhoto == null || rawPhoto.isEmpty) {
      _derivedColors = null;
      return;
    }

    final cached = _paletteCache[rawPhoto];
    if (cached != null) {
      _derivedColors = cached;
      return;
    }

    unawaited(_extractColorsFromPhoto(rawPhoto));
  }

  Future<void> _extractColorsFromPhoto(String rawPhoto) async {
    try {
      final clean =
          rawPhoto.contains(',') ? rawPhoto.split(',').last : rawPhoto;
      final bytes = base64Decode(clean.replaceAll(RegExp(r'\s+'), ''));
      if (bytes.isEmpty) return;

      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 16,
        targetHeight: 16,
      );
      final frame = await codec.getNextFrame();
      final byteData =
          await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      frame.image.dispose();
      codec.dispose();
      if (byteData == null) return;

      final data = byteData.buffer.asUint8List();
      var r1 = 0, g1 = 0, b1 = 0, c1 = 0;
      var r2 = 0, g2 = 0, b2 = 0, c2 = 0;

      final pixelCount = data.length ~/ 4;
      for (var i = 0; i < pixelCount; i++) {
        final offset = i * 4;
        final a = data[offset + 3];
        if (a < 40) continue;
        final r = data[offset];
        final g = data[offset + 1];
        final b = data[offset + 2];
        if (i < pixelCount ~/ 2) {
          r1 += r;
          g1 += g;
          b1 += b;
          c1++;
        } else {
          r2 += r;
          g2 += g;
          b2 += b;
          c2++;
        }
      }

      if (c1 == 0 && c2 == 0) return;
      final first = Color.fromARGB(
        255,
        c1 > 0 ? r1 ~/ c1 : r2 ~/ c2,
        c1 > 0 ? g1 ~/ c1 : g2 ~/ c2,
        c1 > 0 ? b1 ~/ c1 : b2 ~/ c2,
      );
      final second = Color.fromARGB(
        255,
        c2 > 0 ? r2 ~/ c2 : r1 ~/ c1,
        c2 > 0 ? g2 ~/ c2 : g1 ~/ c1,
        c2 > 0 ? b2 ~/ c2 : b1 ~/ c1,
      );

      final result = [first, second];
      if (_paletteCache.length > 80) {
        _paletteCache.clear();
      }
      _paletteCache[rawPhoto] = result;
      if (mounted && widget.fallbackPhotoBase64?.trim() == rawPhoto) {
        setState(() => _derivedColors = result);
      }
    } catch (_) {}
  }

  List<Color> _softenPair(List<Color> rawPair, bool isDark) {
    Color tone(Color base, double shiftHue) {
      final hsl = HSLColor.fromColor(base);
      final sat = hsl.saturation.clamp(0.24, 0.52);
      final light = isDark
          ? hsl.lightness.clamp(0.16, 0.28)
          : hsl.lightness.clamp(0.76, 0.88);
      return hsl
          .withHue((hsl.hue + shiftHue) % 360)
          .withSaturation(sat)
          .withLightness(light)
          .toColor();
    }

    return [tone(rawPair[0], 0), tone(rawPair[1], 14)];
  }

  List<Color> _fallbackColors(bool isDark) {
    if (_derivedColors != null && _derivedColors!.length >= 2) {
      return _softenPair(_derivedColors!, isDark);
    }
    final seed = widget.fallbackSeed?.trim() ?? '';
    if (seed.isNotEmpty) {
      var hash = 0;
      for (final unit in seed.codeUnits) {
        hash = (hash * 31 + unit) & 0x7fffffff;
      }
      final hue = (hash % 360).toDouble();
      final c1 = HSLColor.fromAHSL(
        1,
        hue,
        isDark ? 0.30 : 0.34,
        isDark ? 0.19 : 0.85,
      ).toColor();
      final c2 = HSLColor.fromAHSL(
        1,
        (hue + 24) % 360,
        isDark ? 0.26 : 0.28,
        isDark ? 0.14 : 0.78,
      ).toColor();
      return [c1, c2];
    }

    return isDark
        ? const [AppColors.darkSurfaceAlt, AppColors.darkSurface]
        : const [AppColors.lightSurfaceAlt, AppColors.lightSurface];
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasImage = _cachedBytes != null && _cachedBytes!.isNotEmpty;
    final gradientColors = _fallbackColors(isDark);

    final fallbackWidget = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors,
        ),
      ),
    );

    final bannerBox = SizedBox(
      width: double.infinity,
      height: widget.height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasImage)
            Image.memory(
              _cachedBytes!,
              fit: BoxFit.cover,
              alignment: Alignment.center,
              gaplessPlayback: true,
              filterQuality: FilterQuality.high,
              errorBuilder: (_, __, ___) => fallbackWidget,
            )
          else
            fallbackWidget,
          if (widget.child != null) widget.child!,
        ],
      ),
    );

    if (widget.borderRadius == null) return bannerBox;
    return ClipRRect(
      borderRadius: widget.borderRadius!,
      child: bannerBox,
    );
  }
}
