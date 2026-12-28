import 'dart:math' as math;
import 'dart:ui';

import '../data/models/caption_style.dart';

/// Shared resolution-independent layout & timing specification used by both
/// Flutter preview overlays (`SubtitleOverlay`, `CaptionStylePreview`) and
/// FFmpeg/ASS burn-in (`AssFileWriter`).
class CaptionLayoutSpec {
  /// Reference short side (logical pixels) that `CaptionStyle.fontSize`,
  /// `outlineWidth`, `shadowBlur`, and paddings are authored against.
  static const double referenceShortSide = 360.0;

  /// Canonical background box fill color matching `AppColors.baseCanvas`.
  static const Color boxBaseColor = Color(0xFF000000);

  /// Canonical base text color matching `AppColors.allWhite`.
  static const Color baseTextColor = Color(0xFFFFFFFF);

  final double scale;
  final double fontSize;
  final double outlineWidth;
  final double shadowDepth;
  final double shadowBlur;
  final double paddingH;
  final double paddingV;
  final double marginH;
  final double marginTop;
  final double marginBottom;
  final double boxRadius;
  final double lineHeight;

  const CaptionLayoutSpec({
    required this.scale,
    required this.fontSize,
    required this.outlineWidth,
    required this.shadowDepth,
    required this.shadowBlur,
    required this.paddingH,
    required this.paddingV,
    required this.marginH,
    required this.marginTop,
    required this.marginBottom,
    required this.boxRadius,
    required this.lineHeight,
  });

  /// Scale factor relative to the canonical 360-wide phone preview.
  static double scaleForCanvas(double width, double height) {
    final shortSide = math.min(width, height);
    if (shortSide <= 0) return 1.0;
    return shortSide / referenceShortSide;
  }

  /// Resolves scaled layout metrics for any canvas size (preview or video).
  factory CaptionLayoutSpec.fromStyle(
    CaptionStyle style, {
    required double canvasWidth,
    required double canvasHeight,
  }) {
    final s = scaleForCanvas(canvasWidth, canvasHeight);
    final outline = style.outlineWidth > 0 ? style.outlineWidth * s : 0.0;
    final blur = style.shadowBlur > 0 ? style.shadowBlur * s : 0.0;
    final shadow = style.shadowBlur > 0 ? (style.shadowBlur * 0.35 * s) : 0.0;

    return CaptionLayoutSpec(
      scale: s,
      fontSize: style.fontSize * s,
      outlineWidth: outline,
      shadowDepth: shadow,
      shadowBlur: blur,
      paddingH: 14.0 * s,
      paddingV: 6.0 * s,
      marginH: 16.0 * s,
      marginTop: 16.0 * s,
      marginBottom: 10.0 * s,
      boxRadius: 8.0 * s,
      lineHeight: style.lineHeight,
    );
  }

  /// Maps `SubtitlePosition` + `customY` to a normalized vertical center
  /// fraction `[0.0, 1.0]` inside the video frame.
  ///
  /// Matches Flutter's `Alignment(0, y)` where `-1` is top and `+1` is bottom.
  static double normalizedCenterY(SubtitlePosition position, double customY) {
    switch (position) {
      case SubtitlePosition.top:
        return 0.12;
      case SubtitlePosition.center:
        return 0.50;
      case SubtitlePosition.bottom:
        return 0.88;
      case SubtitlePosition.custom:
        return ((customY.clamp(-0.90, 0.95) + 1.0) / 2.0).clamp(0.05, 0.95);
    }
  }

  /// Whether the given animation type uses active-word highlighting.
  static bool isWordHighlightAnimation(String animationType) {
    return animationType == CaptionStyle.animationHighlight ||
        animationType == CaptionStyle.animationKaraoke;
  }

  /// Splits subtitle text into display words (preserving single spaces).
  static List<String> splitWords(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return const [];
    return trimmed.split(RegExp(r'\s+'));
  }

  /// Computes evenly interpolated per-word durations in centiseconds summing
  /// exactly to `totalDuration` (minimum 1cs per word when possible).
  static List<int> wordDurationsCentis(String text, Duration totalDuration) {
    final words = splitWords(text);
    if (words.isEmpty) return const [];
    final totalCs = math.max(
      words.length,
      (totalDuration.inMilliseconds ~/ 10),
    );
    final baseCs = totalCs ~/ words.length;
    var remainder = totalCs % words.length;

    return List<int>.generate(words.length, (_) {
      final extra = remainder > 0 ? 1 : 0;
      if (remainder > 0) remainder--;
      return baseCs + extra;
    });
  }

  /// Computes the active 0-based word index for [position] inside a segment.
  /// Returns `null` when [position] is outside `[startTime, endTime]` or empty.
  static int? activeWordIndexForPosition({
    required String text,
    required Duration startTime,
    required Duration endTime,
    required Duration position,
  }) {
    if (endTime <= startTime) return null;
    if (position < startTime || position > endTime) return null;
    final words = splitWords(text);
    if (words.isEmpty) return null;

    final elapsedMs = (position - startTime).inMilliseconds;
    final totalMs = (endTime - startTime).inMilliseconds;
    if (totalMs <= 0) return 0;

    final fraction = (elapsedMs / totalMs).clamp(0.0, 0.9999);
    return (fraction * words.length).floor().clamp(0, words.length - 1);
  }
}
