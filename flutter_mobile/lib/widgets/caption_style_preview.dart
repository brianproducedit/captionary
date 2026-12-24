import 'package:flutter/material.dart';

import '../core/caption_layout_spec.dart';
import '../data/models/caption_style.dart';

/// Live caption sample using only the local [CaptionStyle] (no remote assets).
///
/// Mirrors [SubtitleOverlay] and `AssFileWriter` color semantics so the
/// stylization sheet preview matches the studio canvas and exported video.
class CaptionStylePreview extends StatelessWidget {
  final CaptionStyle style;
  final String? text;
  final double? fontSizeOverride;
  final int maxLines;

  const CaptionStylePreview({
    super.key,
    required this.style,
    this.text,
    this.fontSizeOverride,
    this.maxLines = 3,
  });

  @override
  Widget build(BuildContext context) {
    final sample = text ?? style.previewText;
    final fontSize = fontSizeOverride ?? style.fontSize;
    final bool isWordAnim = CaptionLayoutSpec.isWordHighlightAnimation(
      style.animationType,
    );

    final words = sample.split(' ');
    // Highlight the first word in preview when a word-highlight animation is active.
    final int sampleActiveWord = isWordAnim ? 0 : -1;

    List<InlineSpan> buildSpans({Paint? foreground}) {
      return words.asMap().entries.map((entry) {
        final isLast = entry.key == words.length - 1;
        final Color color = !isWordAnim
            ? style.accentColor
            : (entry.key == sampleActiveWord
                  ? style.accentColor
                  : CaptionLayoutSpec.baseTextColor);
        return TextSpan(
          text: isLast ? entry.value : '${entry.value} ',
          style: TextStyle(
            fontFamily: CaptionStyle.fontFamily,
            fontSize: fontSize,
            height: style.lineHeight,
            fontWeight: FontWeight.bold,
            color: foreground == null ? color : null,
            foreground: foreground,
            shadows: style.shadowBlur > 0
                ? [
                    Shadow(
                      color: style.shadowColor.withValues(alpha: 0.85),
                      blurRadius: style.shadowBlur,
                    ),
                  ]
                : null,
          ),
        );
      }).toList();
    }

    final strokePaint = style.outlineWidth > 0
        ? (Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = style.outlineWidth * 2
            ..strokeJoin = StrokeJoin.round
            ..color = style.outlineColor)
        : null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        gradient: style.localTexture,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: CaptionLayoutSpec.boxBaseColor.withValues(
            alpha: style.boxOpacity.clamp(0.0, 1.0),
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (strokePaint != null)
              RichText(
                textAlign: style.textAlign.asTextAlign,
                maxLines: maxLines,
                overflow: TextOverflow.ellipsis,
                text: TextSpan(children: buildSpans(foreground: strokePaint)),
              ),
            RichText(
              textAlign: style.textAlign.asTextAlign,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              text: TextSpan(children: buildSpans()),
            ),
          ],
        ),
      ),
    );
  }
}
