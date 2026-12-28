import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../data/models/caption_style.dart';

/// Corner anchor for the Captionary watermark badge.
enum WatermarkCorner { topRight, topLeft }

/// Resolution-proportional dimensions and placement for the watermark badge.
class WatermarkLayout {
  final int logoSize;
  final int fontSize;
  final int gap;
  final int padH;
  final int padV;
  final int marginX;
  final int marginY;
  final int borderRadius;
  final WatermarkCorner corner;

  const WatermarkLayout({
    required this.logoSize,
    required this.fontSize,
    required this.gap,
    required this.padH,
    required this.padV,
    required this.marginX,
    required this.marginY,
    required this.borderRadius,
    required this.corner,
  });

  factory WatermarkLayout.compute({
    required int outWidth,
    required int outHeight,
    SubtitlePosition captionPosition = SubtitlePosition.bottom,
    CaptionTextAlign captionAlign = CaptionTextAlign.center,
  }) {
    final shortSide = math.min(outWidth, outHeight).clamp(180, 4320);
    final logoSize = (shortSide * 0.048).round().clamp(24, 144);
    final fontSize = (shortSide * 0.024).round().clamp(12, 72);
    final marginX = (shortSide * 0.032).round().clamp(12, 96);
    final marginY = (shortSide * 0.032).round().clamp(12, 96);
    final gap = (logoSize * 0.28).round().clamp(6, 28);
    final padH = (logoSize * 0.32).round().clamp(8, 32);
    final padV = (logoSize * 0.20).round().clamp(4, 20);
    final borderRadius = ((logoSize + padV * 2) / 2).round();

    // Avoid colliding with top-right aligned captions.
    final corner =
        (captionPosition == SubtitlePosition.top &&
            captionAlign == CaptionTextAlign.right)
        ? WatermarkCorner.topLeft
        : WatermarkCorner.topRight;

    return WatermarkLayout(
      logoSize: logoSize,
      fontSize: fontSize,
      gap: gap,
      padH: padH,
      padV: padV,
      marginX: marginX,
      marginY: marginY,
      borderRadius: borderRadius,
      corner: corner,
    );
  }

  /// FFmpeg `overlay` coordinate expression placing the badge in its corner.
  String get ffmpegOverlayExpr => corner == WatermarkCorner.topRight
      ? 'overlay=W-w-$marginX:$marginY'
      : 'overlay=$marginX:$marginY';

  /// ASS alignment code matching this corner (used only in non-badge fallback).
  int get assAlignment => corner == WatermarkCorner.topRight ? 9 : 7;

  /// Horizontal margin for ASS text watermark when paired beside the raw logo.
  int get fallbackTextMarginH => marginX + logoSize + gap;
}

/// Renders a single, anti-aliased RGBA pill badge PNG containing the Captionary
/// logo and attribution label at exact target output resolution.
///
/// Using a unified raster badge guarantees:
/// - Zero collision between icon and text at any resolution or aspect ratio.
/// - Sharp `FilterQuality.high` logo resampling (no blurry 36x36 downscale).
/// - Identical watermark appearance on both ASS and SRT fallback export paths.
class WatermarkRenderer {
  static const String defaultLabel = 'Captioned by Captionary';

  static Future<Uint8List?> renderBadgePng({
    required int outWidth,
    required int outHeight,
    String label = defaultLabel,
    Uint8List? logoBytes,
    WatermarkLayout? layout,
  }) async {
    try {
      final metrics =
          layout ??
          WatermarkLayout.compute(outWidth: outWidth, outHeight: outHeight);

      ui.Image? logoImage;
      if (logoBytes != null && logoBytes.isNotEmpty) {
        try {
          final codec = await ui.instantiateImageCodec(
            logoBytes,
            targetWidth: metrics.logoSize,
            targetHeight: metrics.logoSize,
          );
          final frame = await codec.getNextFrame();
          logoImage = frame.image;
          codec.dispose();
        } catch (_) {
          logoImage = null;
        }
      }

      final textPainter = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            fontFamily: CaptionStyle.fontFamily,
            fontSize: metrics.fontSize.toDouble(),
            fontWeight: FontWeight.w700,
            color: const Color(0xF0FFFFFF),
            height: 1.0,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();

      final hasLogo = logoImage != null;
      final contentW =
          (hasLogo ? metrics.logoSize + metrics.gap : 0) + textPainter.width;
      final contentH = math.max(
        hasLogo ? metrics.logoSize.toDouble() : 0.0,
        textPainter.height,
      );

      final badgeW = (contentW + metrics.padH * 2).ceil();
      final badgeH = (contentH + metrics.padV * 2).ceil();

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, badgeW.toDouble(), badgeH.toDouble()),
      );

      final pillRect = Rect.fromLTWH(
        0.5,
        0.5,
        badgeW.toDouble() - 1.0,
        badgeH.toDouble() - 1.0,
      );
      final pillRRect = RRect.fromRectAndRadius(
        pillRect,
        Radius.circular(metrics.borderRadius.toDouble()),
      );

      // Subtle translucent dark pill so badge stays crisp over light & dark video
      canvas.drawRRect(
        pillRRect,
        Paint()
          ..color = const Color(0x99080C14)
          ..style = PaintingStyle.fill
          ..isAntiAlias = true,
      );
      canvas.drawRRect(
        pillRRect,
        Paint()
          ..color = const Color(0x33FFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.0, metrics.fontSize * 0.06)
          ..isAntiAlias = true,
      );

      var cursorX = metrics.padH.toDouble();
      if (logoImage != null) {
        final logoTop = (badgeH - metrics.logoSize) / 2.0;
        final dstRect = Rect.fromLTWH(
          cursorX,
          logoTop,
          metrics.logoSize.toDouble(),
          metrics.logoSize.toDouble(),
        );
        final srcRect = Rect.fromLTWH(
          0,
          0,
          logoImage.width.toDouble(),
          logoImage.height.toDouble(),
        );
        canvas.drawImageRect(
          logoImage,
          srcRect,
          dstRect,
          Paint()
            ..isAntiAlias = true
            ..filterQuality = FilterQuality.high,
        );
        logoImage.dispose();
        cursorX += metrics.logoSize + metrics.gap;
      }

      final textTop = (badgeH - textPainter.height) / 2.0;
      textPainter.paint(canvas, Offset(cursorX, textTop));

      final picture = recorder.endRecording();
      final image = await picture.toImage(badgeW, badgeH);
      picture.dispose();
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return byteData?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }
}
