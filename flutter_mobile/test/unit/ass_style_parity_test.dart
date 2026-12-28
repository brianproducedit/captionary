import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:captionary/core/ass_file_writer.dart';
import 'package:captionary/core/watermark_renderer.dart';
import 'package:captionary/data/models/caption_style.dart';
import 'package:captionary/data/models/subtitle_segment.dart';

void main() {
  final sampleSegments = [
    SubtitleSegment(
      index: 1,
      text: 'Hello Captionary world',
      startTime: const Duration(seconds: 1),
      endTime: const Duration(seconds: 4),
      isSelected: false,
    ),
  ];

  group('AssFileWriter WYSIWYG Parity', () {
    test(
      'scales font size and keeps outline strictly zero when outlineWidth=0',
      () {
        final style = CaptionStyle(
          name: 'Clean',
          previewText: 'Clean',
          fontSize: 24,
          boxOpacity: 0.0,
          outlineWidth: 0.0,
          shadowBlur: 0.0,
          accentColor: const Color(0xFF00FF88),
          animationType: CaptionStyle.animationNone,
          targetPlatform: 'generic',
        );

        final ass = AssFileWriter.generate(
          segments: sampleSegments,
          style: style,
          playResX: 1080,
          playResY: 1920,
        );

        // 24 * (1080 / 360) = 72
        expect(ass, contains('Style: Default,Lexend,72,'));
        // Accent color (#00FF88 -> BB=88, GG=FF, RR=00) is PrimaryColour when non-word anim.
        expect(ass, contains('&H0088FF00'));
        // Outline and shadow stay strictly 0.
        expect(ass, contains(',1,0,0,2,'));
        expect(ass, isNot(contains('Style: DefaultBox')));
      },
    );

    test(
      'renders continuous DefaultBox layer even when 0 < boxOpacity < 0.4',
      () {
        final style = CaptionStyle(
          name: 'SubtleBox',
          previewText: 'Subtle',
          fontSize: 20,
          boxOpacity: 0.2,
          outlineWidth: 2.0,
          accentColor: const Color(0xFFFFFFFF),
          animationType: CaptionStyle.animationNone,
          targetPlatform: 'generic',
        );

        final ass = AssFileWriter.generate(
          segments: sampleSegments,
          style: style,
          playResX: 720,
          playResY: 1280,
        );

        expect(ass, contains('Style: DefaultBox,Lexend,40,'));
        // Box fill alpha = (1 - 0.2) * 255 = 204 = 0xCC on black baseCanvas (#000000)
        expect(ass, contains('&HCC000000'));
        // Default text still has scaled outline (2 * 2 = 4) on Layer 1.
        expect(ass, contains(',1,4,'));
        expect(ass, contains('Dialogue: 0,0:00:01.00,0:00:04.00,DefaultBox'));
        expect(ass, contains('Dialogue: 1,0:00:01.00,0:00:04.00,Default'));
      },
    );

    test('uses mid-row alignment (4/5/6) with \\pos for custom Y', () {
      final style = CaptionStyle(
        name: 'Custom',
        previewText: 'Custom',
        fontSize: 24,
        boxOpacity: 0.0,
        accentColor: const Color(0xFFFFFFFF),
        animationType: CaptionStyle.animationNone,
        targetPlatform: 'generic',
        position: SubtitlePosition.custom,
        textAlign: CaptionTextAlign.center,
        customY: 0.0,
      );

      final ass = AssFileWriter.generate(
        segments: sampleSegments,
        style: style,
        playResX: 1080,
        playResY: 1920,
      );

      expect(
        AssFileWriter.assAlignment(
          SubtitlePosition.custom,
          CaptionTextAlign.left,
        ),
        4,
      );
      expect(
        AssFileWriter.assAlignment(
          SubtitlePosition.custom,
          CaptionTextAlign.center,
        ),
        5,
      );
      expect(
        AssFileWriter.assAlignment(
          SubtitlePosition.custom,
          CaptionTextAlign.right,
        ),
        6,
      );
      expect(ass, contains(r'{\pos(540,960)}'));
    });

    test(
      'emits highlight word slices, karaoke \\kf, bounce, and minimal tags',
      () {
        final highlight = CaptionStyle(
          name: 'HL',
          previewText: 'HL',
          fontSize: 24,
          boxOpacity: 0.0,
          accentColor: const Color(0xFFFFC107), // BB=07, GG=C1, RR=FF
          animationType: CaptionStyle.animationHighlight,
          targetPlatform: 'tiktok',
        );
        final hlAss = AssFileWriter.generate(
          segments: sampleSegments,
          style: highlight,
          playResX: 720,
          playResY: 1280,
        );
        expect(hlAss, contains(r'{\c&H07C1FF&}Hello{\c&HFFFFFF&}'));
        expect(hlAss, contains(r'{\c&H07C1FF&}Captionary{\c&HFFFFFF&}'));

        final karaokeAss = AssFileWriter.generate(
          segments: sampleSegments,
          style: highlight.copyWith(
            animationType: CaptionStyle.animationKaraoke,
          ),
          playResX: 720,
          playResY: 1280,
        );
        expect(karaokeAss, contains(r'{\kf100}Hello'));

        final minimalAss = AssFileWriter.generate(
          segments: sampleSegments,
          style: highlight.copyWith(
            animationType: CaptionStyle.animationMinimal,
          ),
          playResX: 720,
          playResY: 1280,
        );
        expect(minimalAss, contains(r'{\fad('));

        final bounceAss = AssFileWriter.generate(
          segments: sampleSegments,
          style: highlight.copyWith(
            animationType: CaptionStyle.animationBounce,
          ),
          playResX: 720,
          playResY: 1280,
        );
        expect(bounceAss, contains(r'\fscx'));
        expect(bounceAss, contains(r'\t(0,130,\fscx100\fscy100)'));
      },
    );

    test('offsets fallback ASS watermark away from logo PNG', () {
      final wm = WatermarkLayout.compute(outWidth: 1080, outHeight: 1920);
      final ass = AssFileWriter.generate(
        segments: sampleSegments,
        style: CaptionStyle(
          name: 'Default',
          previewText: 'Default',
          fontSize: 24,
          boxOpacity: 0.0,
          accentColor: const Color(0xFFFFFFFF),
          animationType: CaptionStyle.animationNone,
          targetPlatform: 'generic',
        ),
        playResX: 1080,
        playResY: 1920,
        showWatermark: true,
        watermarkLayout: wm,
      );
      // Right margin leaves room for logoSize + gap so text and logo never collide.
      expect(
        ass,
        contains(
          ',${wm.assAlignment},${wm.marginX},${wm.fallbackTextMarginH},${wm.marginY},1',
        ),
      );
    });
  });
}
