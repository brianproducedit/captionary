import 'dart:ui';

import '../data/models/caption_style.dart';
import '../data/models/subtitle_segment.dart';
import 'caption_layout_spec.dart';
import 'watermark_renderer.dart';

/// Pure generator for Advanced SubStation Alpha (.ass v4.00+) subtitles.
///
/// Consumes [CaptionLayoutSpec] so font sizes, outlines, shadows, margins,
/// box opacity/color, anchor positions, and word animations stay aligned with
/// the Flutter studio preview across 720p, 1080p, and 4K outputs.
class AssFileWriter {
  /// Converts a Flutter [Color] to ASS `&HAABBGGRR` format.
  ///
  /// In ASS v4+, alpha is inverted: `00` represents fully opaque and `FF` represents
  /// fully transparent. The color channels are ordered Blue, Green, Red.
  static String colorToAss(Color color, {double? opacityOverride}) {
    final double effectiveOpacity = (opacityOverride != null)
        ? (color.a * opacityOverride).clamp(0.0, 1.0)
        : color.a;
    final int alphaAss = ((1.0 - effectiveOpacity) * 255.0).round().clamp(
      0,
      255,
    );
    final int red = (color.r * 255.0).round().clamp(0, 255);
    final int green = (color.g * 255.0).round().clamp(0, 255);
    final int blue = (color.b * 255.0).round().clamp(0, 255);

    final String aa = alphaAss.toRadixString(16).padLeft(2, '0').toUpperCase();
    final String bb = blue.toRadixString(16).padLeft(2, '0').toUpperCase();
    final String gg = green.toRadixString(16).padLeft(2, '0').toUpperCase();
    final String rr = red.toRadixString(16).padLeft(2, '0').toUpperCase();

    return '&H$aa$bb$gg$rr';
  }

  /// Converts a Flutter [Color] to an inline ASS override color `&HBBGGRR&`.
  static String colorToInlineOverride(Color color) {
    final int red = (color.r * 255.0).round().clamp(0, 255);
    final int green = (color.g * 255.0).round().clamp(0, 255);
    final int blue = (color.b * 255.0).round().clamp(0, 255);

    final String bb = blue.toRadixString(16).padLeft(2, '0').toUpperCase();
    final String gg = green.toRadixString(16).padLeft(2, '0').toUpperCase();
    final String rr = red.toRadixString(16).padLeft(2, '0').toUpperCase();

    return '&H$bb$gg$rr&';
  }

  /// Calculates ASS alignment number (1 to 9) based on position and text alignment.
  ///
  /// Numpad coordinates:
  /// 7: Top Left,    8: Top Center,    9: Top Right
  /// 4: Mid Left,    5: Mid Center,    6: Mid Right
  /// 1: Bottom Left, 2: Bottom Center, 3: Bottom Right
  ///
  /// [SubtitlePosition.custom] intentionally uses mid-row (`4/5/6`) so `{\pos}`
  /// anchors the vertical center of the caption just like Flutter's
  /// `Alignment(0, customY)`.
  static int assAlignment(
    SubtitlePosition position,
    CaptionTextAlign textAlign,
  ) {
    switch (position) {
      case SubtitlePosition.top:
        switch (textAlign) {
          case CaptionTextAlign.left:
            return 7;
          case CaptionTextAlign.center:
            return 8;
          case CaptionTextAlign.right:
            return 9;
        }
      case SubtitlePosition.center:
      case SubtitlePosition.custom:
        switch (textAlign) {
          case CaptionTextAlign.left:
            return 4;
          case CaptionTextAlign.center:
            return 5;
          case CaptionTextAlign.right:
            return 6;
        }
      case SubtitlePosition.bottom:
        switch (textAlign) {
          case CaptionTextAlign.left:
            return 1;
          case CaptionTextAlign.center:
            return 2;
          case CaptionTextAlign.right:
            return 3;
        }
    }
  }

  /// Formats a [Duration] into ASS timestamp format: `H:MM:SS.cc` (centiseconds).
  static String formatAssTime(Duration duration) {
    final safe = duration.isNegative ? Duration.zero : duration;
    final int hours = safe.inHours;
    final String minutes = safe.inMinutes
        .remainder(60)
        .toString()
        .padLeft(2, '0');
    final String seconds = safe.inSeconds
        .remainder(60)
        .toString()
        .padLeft(2, '0');
    final String centis = (safe.inMilliseconds.remainder(1000) ~/ 10)
        .toString()
        .padLeft(2, '0');
    return '$hours:$minutes:$seconds.$centis';
  }

  /// Escapes ASS special characters in dialogue text to prevent style tag injection
  /// and ensure proper line wrapping.
  static String escapeText(String text) {
    var escaped = text
        .replaceAll('{', '｛')
        .replaceAll('}', '｝')
        .replaceAll(r'\', '＼');
    // Convert newlines to ASS line break
    escaped = escaped
        .replaceAll('\r\n', r'\N')
        .replaceAll('\n', r'\N')
        .replaceAll('\r', r'\N');
    return escaped;
  }

  /// Formats a double cleanly for ASS style fields (no unnecessary decimals).
  static String _fmtNum(double value) {
    if (value == value.roundToDouble()) return value.round().toString();
    return value.toStringAsFixed(1);
  }

  /// Applies visible extra spacing between explicit line breaks based on
  /// `style.lineHeight` when greater than `1.2`.
  static String _applyLineHeight(String escapedText, CaptionLayoutSpec spec) {
    if (!escapedText.contains(r'\N')) return escapedText;
    final extraRatio = spec.lineHeight - 1.2;
    if (extraRatio <= 0.05) return escapedText;
    final spacerSize = (extraRatio * spec.fontSize).round().clamp(2, 64);
    final baseSize = spec.fontSize.round().clamp(8, 300);
    return escapedText.replaceAll(
      r'\N',
      '\\N{\\fs$spacerSize}\\h\\N{\\fs$baseSize}',
    );
  }

  /// Generates the complete ASS file content.
  static String generate({
    required List<SubtitleSegment> segments,
    required CaptionStyle style,
    int playResX = 1080,
    int playResY = 1920,
    String scriptTitle = 'Captionary Subtitles',
    bool showWatermark = false,
    String watermarkText = WatermarkRenderer.defaultLabel,
    Duration? videoDuration,
    WatermarkLayout? watermarkLayout,
  }) {
    final buffer = StringBuffer();
    final spec = CaptionLayoutSpec.fromStyle(
      style,
      canvasWidth: playResX.toDouble(),
      canvasHeight: playResY.toDouble(),
    );

    // 1. Script Info
    buffer.writeln('[Script Info]');
    buffer.writeln('Title: $scriptTitle');
    buffer.writeln('ScriptType: v4.00+');
    buffer.writeln('WrapStyle: 0');
    buffer.writeln('ScaledBorderAndShadow: yes');
    buffer.writeln('PlayResX: $playResX');
    buffer.writeln('PlayResY: $playResY');
    buffer.writeln();

    // 2. V4+ Styles
    buffer.writeln('[V4+ Styles]');
    buffer.writeln(
      'Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, '
      'OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, '
      'ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, '
      'Alignment, MarginL, MarginR, MarginV, Encoding',
    );

    final bool isKaraoke = style.animationType == CaptionStyle.animationKaraoke;
    final bool isHighlight =
        style.animationType == CaptionStyle.animationHighlight;

    // Color parity with Flutter preview:
    // - Word animations: white base + accentColor on active/filled words.
    // - Static/minimal/bounce: accentColor is the caption fill color.
    final Color primaryFill = isKaraoke
        ? style.accentColor
        : (isHighlight ? CaptionLayoutSpec.baseTextColor : style.accentColor);
    final Color secondaryFill = isKaraoke
        ? CaptionLayoutSpec.baseTextColor
        : style.accentColor;

    final String primaryColour = colorToAss(primaryFill);
    final String secondaryColour = colorToAss(secondaryFill);
    final String outlineColour = colorToAss(style.outlineColor);
    final String shadowColour = style.shadowBlur > 0
        ? colorToAss(style.shadowColor, opacityOverride: 0.85)
        : '&HFF000000';

    // Text layer always uses BorderStyle=1 so `outlineWidth == 0` stays strictly 0
    // and stroke outlines still render even when a background box is enabled.
    final double outline = spec.outlineWidth > 0 ? spec.outlineWidth : 0.0;
    final double shadow = spec.shadowDepth > 0 ? spec.shadowDepth : 0.0;
    final int alignment = assAlignment(style.position, style.textAlign);

    final int marginL = spec.marginH.round().clamp(12, playResX ~/ 4);
    final int marginR = marginL;
    final int marginV = switch (style.position) {
      SubtitlePosition.top => spec.marginTop.round().clamp(8, playResY ~/ 4),
      SubtitlePosition.bottom =>
        ((playResY * 0.05) + spec.marginBottom).round().clamp(
          8,
          playResY ~/ 3,
        ),
      SubtitlePosition.center || SubtitlePosition.custom => 0,
    };

    final int fontSizePx = spec.fontSize.round().clamp(8, 360);

    // Optional Layer-0 Box style for continuous boxOpacity (0.01..1.0) using
    // libass BorderStyle=3 where OutlineColour IS the fill color of the box.
    final bool hasBox = style.boxOpacity > 0.001;
    if (hasBox) {
      final String boxFillColour = colorToAss(
        CaptionLayoutSpec.boxBaseColor,
        opacityOverride: style.boxOpacity,
      );
      final double boxPadding = spec.paddingV.clamp(2.0, 48.0);
      buffer.writeln(
        'Style: DefaultBox,${CaptionStyle.fontFamily},$fontSizePx,'
        '&HFF000000,&HFF000000,$boxFillColour,&HFF000000,'
        '1,0,0,0,100,100,0,0,3,${_fmtNum(boxPadding)},0,'
        '$alignment,$marginL,$marginR,$marginV,1',
      );
    }

    // Text style (Layer 1)
    buffer.writeln(
      'Style: Default,${CaptionStyle.fontFamily},$fontSizePx,'
      '$primaryColour,$secondaryColour,$outlineColour,$shadowColour,'
      '1,0,0,0,100,100,0,0,1,${_fmtNum(outline)},${_fmtNum(shadow)},'
      '$alignment,$marginL,$marginR,$marginV,1',
    );

    if (showWatermark) {
      final wm =
          watermarkLayout ??
          WatermarkLayout.compute(
            outWidth: playResX,
            outHeight: playResY,
            captionPosition: style.position,
            captionAlign: style.textAlign,
          );
      final int wmAlign = wm.assAlignment;
      final int wmMarginL = wm.corner == WatermarkCorner.topLeft
          ? wm.fallbackTextMarginH
          : wm.marginX;
      final int wmMarginR = wm.corner == WatermarkCorner.topRight
          ? wm.fallbackTextMarginH
          : wm.marginX;
      final int wmMarginV = wm.marginY;
      buffer.writeln(
        'Style: Watermark,${CaptionStyle.fontFamily},${wm.fontSize},'
        '&H18FFFFFF,&H000000FF,&H80000000,&H99000000,'
        '1,0,0,0,100,100,0,0,1,1.5,0.8,'
        '$wmAlign,$wmMarginL,$wmMarginR,$wmMarginV,1',
      );
    }
    buffer.writeln();

    // 3. Events
    buffer.writeln('[Events]');
    buffer.writeln(
      'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text',
    );

    // Sort segments monotonically by startTime
    final sorted = List<SubtitleSegment>.from(segments)
      ..sort((a, b) => a.startTime.compareTo(b.startTime));

    if (showWatermark) {
      final Duration watermarkEnd =
          videoDuration ??
          (sorted.isNotEmpty
              ? sorted.last.endTime + const Duration(seconds: 5)
              : const Duration(hours: 1));
      final String endStr = formatAssTime(watermarkEnd);
      final String safeWatermark = escapeText(watermarkText);
      buffer.writeln(
        'Dialogue: 1,0:00:00.00,$endStr,Watermark,,0,0,0,,$safeWatermark',
      );
    }

    final String posTag = _buildPosTag(
      style: style,
      playResX: playResX,
      playResY: playResY,
      marginL: marginL,
      marginR: marginR,
    );
    final String animPrefix = _buildAnimPrefix(style);

    for (final seg in sorted) {
      if (seg.startTime >= seg.endTime) continue;
      final rawTrimmed = seg.text.trim();
      if (rawTrimmed.isEmpty) continue;

      final startStr = formatAssTime(seg.startTime);
      final endStr = formatAssTime(seg.endTime);
      final escapedBase = _applyLineHeight(escapeText(rawTrimmed), spec);

      // Layer 0: continuous-opacity background box matching Flutter card.
      if (hasBox) {
        final boxTags = '$posTag$animPrefix';
        final boxPrefix = boxTags.isNotEmpty ? '{$boxTags}' : '';
        buffer.writeln(
          'Dialogue: 0,$startStr,$endStr,DefaultBox,,0,0,0,,$boxPrefix$escapedBase',
        );
      }

      if (isHighlight) {
        final words = CaptionLayoutSpec.splitWords(rawTrimmed);
        if (words.length <= 1 || rawTrimmed.contains('\n')) {
          final tags = '$posTag$animPrefix';
          final prefix = tags.isNotEmpty ? '{$tags}' : '';
          buffer.writeln(
            'Dialogue: 1,$startStr,$endStr,Default,,0,0,0,,$prefix$escapedBase',
          );
          continue;
        }
        final durationsCs = CaptionLayoutSpec.wordDurationsCentis(
          rawTrimmed,
          seg.endTime - seg.startTime,
        );
        final accentOverride = colorToInlineOverride(style.accentColor);
        final baseOverride = colorToInlineOverride(
          CaptionLayoutSpec.baseTextColor,
        );
        var cursorMs = seg.startTime.inMilliseconds;
        for (var i = 0; i < words.length; i++) {
          final sliceStart = Duration(milliseconds: cursorMs);
          final sliceEnd = (i == words.length - 1)
              ? seg.endTime
              : Duration(milliseconds: cursorMs + durationsCs[i] * 10);
          cursorMs = sliceEnd.inMilliseconds;
          if (sliceEnd <= sliceStart) continue;

          final lineBuf = StringBuffer();
          if (posTag.isNotEmpty || (i == 0 && animPrefix.isNotEmpty)) {
            lineBuf.write('{');
            lineBuf.write(posTag);
            if (i == 0) lineBuf.write(animPrefix);
            lineBuf.write('}');
          }
          for (var j = 0; j < words.length; j++) {
            final safeWord = escapeText(words[j]);
            if (j == i) {
              lineBuf.write('{\\c$accentOverride}$safeWord{\\c$baseOverride}');
            } else {
              lineBuf.write(safeWord);
            }
            if (j < words.length - 1) lineBuf.write(' ');
          }

          buffer.writeln(
            'Dialogue: 1,${formatAssTime(sliceStart)},${formatAssTime(sliceEnd)},Default,,0,0,0,,${lineBuf.toString()}',
          );
        }
      } else if (isKaraoke && !rawTrimmed.contains('\n')) {
        final words = CaptionLayoutSpec.splitWords(rawTrimmed);
        final durationsCs = CaptionLayoutSpec.wordDurationsCentis(
          rawTrimmed,
          seg.endTime - seg.startTime,
        );
        final kBuf = StringBuffer();
        if (posTag.isNotEmpty || animPrefix.isNotEmpty) {
          kBuf.write('{$posTag$animPrefix}');
        }
        for (var i = 0; i < words.length; i++) {
          kBuf.write('{\\kf${durationsCs[i]}}${escapeText(words[i])}');
          if (i < words.length - 1) kBuf.write(' ');
        }
        buffer.writeln(
          'Dialogue: 1,$startStr,$endStr,Default,,0,0,0,,${kBuf.toString()}',
        );
      } else {
        final tags = '$posTag$animPrefix';
        final prefix = tags.isNotEmpty ? '{$tags}' : '';
        buffer.writeln(
          'Dialogue: 1,$startStr,$endStr,Default,,0,0,0,,$prefix$escapedBase',
        );
      }
    }

    return buffer.toString();
  }

  static String _buildPosTag({
    required CaptionStyle style,
    required int playResX,
    required int playResY,
    required int marginL,
    required int marginR,
  }) {
    if (style.position != SubtitlePosition.custom) return '';
    final int posX = switch (style.textAlign) {
      CaptionTextAlign.left => marginL,
      CaptionTextAlign.center => (playResX / 2.0).round(),
      CaptionTextAlign.right => playResX - marginR,
    };
    final fracY = CaptionLayoutSpec.normalizedCenterY(
      SubtitlePosition.custom,
      style.customY,
    );
    final int posY = (playResY * fracY).round().clamp(24, playResY - 24);
    return '\\pos($posX,$posY)';
  }

  static String _buildAnimPrefix(CaptionStyle style) {
    final intensity = style.animationIntensity.clamp(0.0, 1.0);
    switch (style.animationType) {
      case CaptionStyle.animationMinimal:
        final fadeMs = (120 + (intensity * 100)).round().clamp(80, 260);
        return '\\fad($fadeMs,$fadeMs)';
      case CaptionStyle.animationBounce:
        final startScale = (100 - (10 + intensity * 12)).round().clamp(76, 92);
        return '\\fscx$startScale\\fscy$startScale\\t(0,130,\\fscx100\\fscy100)';
      default:
        return '';
    }
  }
}
