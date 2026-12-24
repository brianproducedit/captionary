import 'package:flutter/material.dart';

import '../core/caption_layout_spec.dart';
import '../data/models/caption_style.dart';
import '../data/models/subtitle_segment.dart';

/// Renders a styled subtitle overlay on top of a video canvas.
///
/// Uses [CaptionLayoutSpec] so font sizes, outlines, shadows, padding,
/// box opacity, colors, and vertical positioning match `AssFileWriter` export
/// output 1:1 across preview and exported resolutions.
class SubtitleOverlay extends StatelessWidget {
  /// The subtitle segment to display. If null, the overlay is hidden.
  final SubtitleSegment? segment;

  /// The caption style preset controlling font size, opacity, and accent.
  final CaptionStyle style;

  /// Index of the word currently being spoken (0-based). If null, no word
  /// is highlighted.
  final int? activeWordIndex;

  /// Optional callback invoked when dragging vertically on the subtitle box.
  final ValueChanged<double>? onPositionDelta;

  const SubtitleOverlay({
    super.key,
    required this.segment,
    required this.style,
    this.activeWordIndex,
    this.onPositionDelta,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final hasBoundedSize =
            constraints.hasBoundedWidth &&
            constraints.hasBoundedHeight &&
            constraints.maxWidth > 0 &&
            constraints.maxHeight > 0;
        final canvasW = hasBoundedSize
            ? constraints.maxWidth
            : CaptionLayoutSpec.referenceShortSide;
        final canvasH = hasBoundedSize
            ? constraints.maxHeight
            : CaptionLayoutSpec.referenceShortSide * (16 / 9);
        final spec = CaptionLayoutSpec.fromStyle(
          style,
          canvasWidth: canvasW,
          canvasHeight: canvasH,
        );

        final alignment = _getAlignment();
        final double topPad = style.position == SubtitlePosition.top
            ? spec.marginTop
            : spec.paddingV;
        final double bottomPad = style.position == SubtitlePosition.bottom
            ? spec.marginBottom
            : spec.paddingV;

        return AnimatedOpacity(
          opacity: segment != null ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOut,
          child: segment != null
              ? Align(
                  alignment: alignment,
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: spec.marginH,
                      right: spec.marginH,
                      top: topPad,
                      bottom: bottomPad,
                    ),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragUpdate: onPositionDelta != null
                          ? (details) =>
                                onPositionDelta!(details.primaryDelta ?? 0.0)
                          : null,
                      child: _buildOverlay(context, spec),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        );
      },
    );
  }

  AlignmentGeometry _getAlignment() {
    switch (style.position) {
      case SubtitlePosition.top:
        return switch (style.textAlign) {
          CaptionTextAlign.left => Alignment.topLeft,
          CaptionTextAlign.center => Alignment.topCenter,
          CaptionTextAlign.right => Alignment.topRight,
        };
      case SubtitlePosition.center:
        return switch (style.textAlign) {
          CaptionTextAlign.left => Alignment.centerLeft,
          CaptionTextAlign.center => Alignment.center,
          CaptionTextAlign.right => Alignment.centerRight,
        };
      case SubtitlePosition.bottom:
        return switch (style.textAlign) {
          CaptionTextAlign.left => const Alignment(-1.0, 0.90),
          CaptionTextAlign.center => const Alignment(0.0, 0.90),
          CaptionTextAlign.right => const Alignment(1.0, 0.90),
        };
      case SubtitlePosition.custom:
        final x = switch (style.textAlign) {
          CaptionTextAlign.left => -1.0,
          CaptionTextAlign.center => 0.0,
          CaptionTextAlign.right => 1.0,
        };
        return Alignment(x, style.customY);
    }
  }

  TextStyle _baseStyle(
    BuildContext context,
    CaptionLayoutSpec spec, {
    Color? color,
    Paint? foreground,
  }) {
    return Theme.of(context).textTheme.bodyMedium!.copyWith(
      fontFamily: CaptionStyle.fontFamily,
      fontSize: spec.fontSize,
      height: spec.lineHeight,
      fontWeight: FontWeight.bold,
      color: foreground == null ? color : null,
      foreground: foreground,
      shadows: spec.shadowBlur > 0
          ? [
              Shadow(
                color: style.shadowColor.withValues(alpha: 0.85),
                blurRadius: spec.shadowBlur,
              ),
            ]
          : null,
    );
  }

  Widget _buildOverlay(BuildContext context, CaptionLayoutSpec spec) {
    final text = segment!.text;
    final words = text.split(' ');
    final bool isHighlight =
        style.animationType == CaptionStyle.animationHighlight;
    final bool isKaraoke = style.animationType == CaptionStyle.animationKaraoke;
    final bool isWordAnim = isHighlight || isKaraoke;

    List<InlineSpan> spans({Paint? foreground}) {
      return words.asMap().entries.map((entry) {
        final isLastWord = entry.key == words.length - 1;
        final Color wordColor;
        if (!isWordAnim) {
          // Match AssFileWriter: accentColor is the fill color for non-word animations.
          wordColor = style.accentColor;
        } else if (isKaraoke && activeWordIndex != null) {
          wordColor = entry.key <= activeWordIndex!
              ? style.accentColor
              : CaptionLayoutSpec.baseTextColor;
        } else if (isHighlight && entry.key == activeWordIndex) {
          wordColor = style.accentColor;
        } else {
          wordColor = CaptionLayoutSpec.baseTextColor;
        }

        return TextSpan(
          text: isLastWord ? entry.value : '${entry.value} ',
          style: _baseStyle(
            context,
            spec,
            color: wordColor,
            foreground: foreground,
          ),
        );
      }).toList();
    }

    final fill = RichText(
      textAlign: style.textAlign.asTextAlign,
      text: TextSpan(children: spans()),
    );

    Widget body = fill;
    if (spec.outlineWidth > 0) {
      final strokePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = spec.outlineWidth * 2
        ..strokeJoin = StrokeJoin.round
        ..color = style.outlineColor;
      body = Stack(
        alignment: Alignment.center,
        children: [
          RichText(
            textAlign: style.textAlign.asTextAlign,
            text: TextSpan(children: spans(foreground: strokePaint)),
          ),
          fill,
        ],
      );
    }

    if (style.boxOpacity <= 0.001) {
      return body;
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: spec.paddingH,
        vertical: spec.paddingV,
      ),
      decoration: BoxDecoration(
        color: CaptionLayoutSpec.boxBaseColor.withValues(
          alpha: style.boxOpacity.clamp(0.0, 1.0),
        ),
        borderRadius: BorderRadius.circular(spec.boxRadius),
      ),
      child: body,
    );
  }
}
