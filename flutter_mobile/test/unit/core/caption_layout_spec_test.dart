import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:captionary/core/caption_layout_spec.dart';
import 'package:captionary/data/models/caption_style.dart';

void main() {
  group('CaptionLayoutSpec', () {
    final baseStyle = CaptionStyle(
      name: 'Test',
      previewText: 'Hello world test',
      fontSize: 24,
      boxOpacity: 0.5,
      accentColor: const Color(0xFF4CAF50),
      outlineWidth: 2.0,
      shadowBlur: 6.0,
      animationType: CaptionStyle.animationHighlight,
      targetPlatform: 'tiktok',
    );

    test('scales proportionally from 360px preview to 720p, 1080p, and 4K', () {
      final preview = CaptionLayoutSpec.fromStyle(
        baseStyle,
        canvasWidth: 360,
        canvasHeight: 640,
      );
      final p720 = CaptionLayoutSpec.fromStyle(
        baseStyle,
        canvasWidth: 720,
        canvasHeight: 1280,
      );
      final p1080 = CaptionLayoutSpec.fromStyle(
        baseStyle,
        canvasWidth: 1080,
        canvasHeight: 1920,
      );
      final p4k = CaptionLayoutSpec.fromStyle(
        baseStyle,
        canvasWidth: 2160,
        canvasHeight: 3840,
      );

      expect(preview.fontSize, closeTo(24.0, 0.01));
      expect(p720.fontSize, closeTo(48.0, 0.01));
      expect(p1080.fontSize, closeTo(72.0, 0.01));
      expect(p4k.fontSize, closeTo(144.0, 0.01));

      expect(p1080.outlineWidth, closeTo(6.0, 0.01));
      expect(p1080.marginH, closeTo(48.0, 0.01));
    });

    test('keeps outlineWidth strictly zero when disabled', () {
      final zeroOutline = baseStyle.copyWith(outlineWidth: 0, shadowBlur: 0);
      final spec = CaptionLayoutSpec.fromStyle(
        zeroOutline,
        canvasWidth: 1080,
        canvasHeight: 1920,
      );
      expect(spec.outlineWidth, 0.0);
      expect(spec.shadowDepth, 0.0);
      expect(spec.shadowBlur, 0.0);
    });

    test('computes normalized vertical center matching Flutter Alignment', () {
      expect(
        CaptionLayoutSpec.normalizedCenterY(SubtitlePosition.custom, -1.0),
        closeTo(0.05, 0.001),
      );
      expect(
        CaptionLayoutSpec.normalizedCenterY(SubtitlePosition.custom, 0.0),
        closeTo(0.50, 0.001),
      );
      expect(
        CaptionLayoutSpec.normalizedCenterY(SubtitlePosition.custom, 0.8),
        closeTo(0.90, 0.001),
      );
    });

    test('computes evenly distributed word durations and active indices', () {
      final durations = CaptionLayoutSpec.wordDurationsCentis(
        'One two three four',
        const Duration(seconds: 2),
      );
      expect(durations.length, 4);
      expect(durations.reduce((a, b) => a + b), 200);

      expect(
        CaptionLayoutSpec.activeWordIndexForPosition(
          text: 'One two three four',
          startTime: const Duration(seconds: 1),
          endTime: const Duration(seconds: 5),
          position: const Duration(milliseconds: 1100),
        ),
        0,
      );
      expect(
        CaptionLayoutSpec.activeWordIndexForPosition(
          text: 'One two three four',
          startTime: const Duration(seconds: 1),
          endTime: const Duration(seconds: 5),
          position: const Duration(milliseconds: 4500),
        ),
        3,
      );
      expect(
        CaptionLayoutSpec.activeWordIndexForPosition(
          text: 'One two three four',
          startTime: const Duration(seconds: 1),
          endTime: const Duration(seconds: 5),
          position: const Duration(milliseconds: 500),
        ),
        isNull,
      );
    });
  });
}
