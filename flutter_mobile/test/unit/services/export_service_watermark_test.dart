import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:captionary/core/watermark_renderer.dart';
import 'package:captionary/data/models/caption_style.dart';
import 'package:captionary/data/models/export_job.dart';
import 'package:captionary/data/models/subtitle_segment.dart';
import 'package:captionary/data/services/ffmpeg_export_service.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_session.dart';

class _FakeSession implements FFmpegSession {
  final int _id;
  final ReturnCode _code;
  _FakeSession(this._id, this._code);

  @override
  Future<ReturnCode?> getReturnCode() async => _code;

  @override
  int? getSessionId() => _id;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late File sampleVideo;
  late File sampleLogo;
  late File sampleBadge;
  late List<SubtitleSegment> segments;
  late CaptionStyle style;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('captionary_wm_test_');
    sampleVideo = File('${tempDir.path}/input.mp4')..writeAsStringSync('dummy');
    sampleLogo = File('${tempDir.path}/captionary_logo.png')
      ..writeAsStringSync('logo_data');
    sampleBadge = File('${tempDir.path}/watermark_badge.png')
      ..writeAsStringSync('badge_data');

    segments = [
      SubtitleSegment(
        index: 1,
        text: 'Test watermark',
        startTime: const Duration(seconds: 1),
        endTime: const Duration(seconds: 4),
        isSelected: false,
      ),
    ];

    style = CaptionStyle(
      name: 'Default',
      previewText: 'Preview',
      fontSize: 24,
      boxOpacity: 0.0,
      accentColor: const Color(0xFFFFFFFF),
      animationType: CaptionStyle.animationNone,
      targetPlatform: 'tiktok',
    );
  });

  tearDown(() {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  test(
    'burnCaptions enforces 720p lanczos scaling on portrait 1080x1920 video',
    () async {
      String? executedCommand;
      final outputPath = '${tempDir.path}/output_720p.mp4';

      final service = FfmpegExportService(
        tempDirResolver: () async => tempDir,
        outputValidator: (_) async => true,
        fontDirResolver: () async => null,
        metadataExtractor: (path) async => {
          'resolution': '1080x1920',
          'duration': const Duration(seconds: 5),
        },
        ffmpegAsyncRunner: (cmd, onComplete, logCb, statCb) async {
          executedCommand = cmd;
          final partFile = File('$outputPath.part');
          partFile.writeAsStringSync('video content');
          onComplete(_FakeSession(1, ReturnCode(0)));
        },
      );

      final stream = service.burnCaptions(
        videoPath: sampleVideo.path,
        segments: segments,
        style: style,
        outputPath: outputPath,
        videoDuration: const Duration(seconds: 5),
        includeWatermark: false,
        targetMaxResolution: 720,
      );

      final events = await stream.toList();

      expect(executedCommand, isNotNull);
      expect(
        executedCommand,
        contains('scale=720:1280:flags=lanczos,setsar=1'),
      );
      expect(executedCommand, contains('-movflags +faststart'));
      expect(events.any((e) => e.resolution == '720x1280'), isTrue);
      expect(events.last.state, ExportState.complete);
    },
  );

  test('burnCaptions overlays proportional lanczos logo fallback when badge unavailable', () async {
    String? executedCommand;
    final outputPath = '${tempDir.path}/output_wm.mp4';
    final wm = WatermarkLayout.compute(outWidth: 720, outHeight: 1280);

    final service = FfmpegExportService(
      tempDirResolver: () async => tempDir,
      outputValidator: (_) async => true,
      fontDirResolver: () async => null,
      logoPathResolver: () async => sampleLogo.path,
      metadataExtractor: (path) async => {
        'resolution': '720x1280',
        'duration': const Duration(seconds: 5),
      },
      ffmpegAsyncRunner: (cmd, onComplete, logCb, statCb) async {
        executedCommand = cmd;
        final partFile = File('$outputPath.part');
        partFile.writeAsStringSync('video content');
        onComplete(_FakeSession(1, ReturnCode(0)));
      },
    );

    final stream = service.burnCaptions(
      videoPath: sampleVideo.path,
      segments: segments,
      style: style,
      outputPath: outputPath,
      videoDuration: const Duration(seconds: 5),
      includeWatermark: true,
      targetMaxResolution: 720,
    );

    final events = await stream.toList();

    expect(executedCommand, isNotNull);
    expect(executedCommand, contains('-filter_complex'));
    expect(
      executedCommand,
      contains(FfmpegExportService.quoteCommandPath(sampleLogo.path)),
    );
    expect(
      executedCommand,
      contains(
        'scale=${wm.logoSize}:${wm.logoSize}:flags=lanczos:force_original_aspect_ratio=decrease',
      ),
    );
    expect(executedCommand, contains(wm.ffmpegOverlayExpr));
    expect(events.last.state, ExportState.complete);
  });

  test('burnCaptions uses unified watermark badge PNG on both ASS and SRT fallback', () async {
    final commands = <String>[];
    final outputPath = '${tempDir.path}/output_badge.mp4';
    final wm = WatermarkLayout.compute(outWidth: 1080, outHeight: 1920);

    final service = FfmpegExportService(
      tempDirResolver: () async => tempDir,
      outputValidator: (_) async => true,
      fontDirResolver: () async => null,
      watermarkBadgeResolver: ({
        required tempDir,
        required outWidth,
        required outHeight,
        required layout,
        required jobId,
      }) async => sampleBadge.path,
      metadataExtractor: (path) async => {
        'resolution': '1080x1920',
        'duration': const Duration(seconds: 5),
      },
      ffmpegAsyncRunner: (cmd, onComplete, logCb, statCb) async {
        commands.add(cmd);
        if (commands.length == 1) {
          onComplete(_FakeSession(1, ReturnCode(1)));
        } else {
          File('$outputPath.part').writeAsStringSync('fallback video');
          onComplete(_FakeSession(2, ReturnCode(0)));
        }
      },
    );

    final events = await service
        .burnCaptions(
          videoPath: sampleVideo.path,
          segments: segments,
          style: style,
          outputPath: outputPath,
          videoDuration: const Duration(seconds: 5),
          includeWatermark: true,
          targetMaxResolution: 1080,
        )
        .toList();

    expect(commands.length, 2);
    expect(
      commands[0],
      contains(FfmpegExportService.quoteCommandPath(sampleBadge.path)),
    );
    expect(commands[0], contains(wm.ffmpegOverlayExpr));
    expect(
      commands[1],
      contains(FfmpegExportService.quoteCommandPath(sampleBadge.path)),
    );
    expect(commands[1], contains(wm.ffmpegOverlayExpr));
    expect(commands[1], contains('-c:v mpeg4'));
    expect(commands[1], contains('PrimaryColour='));
    expect(events.last.state, ExportState.complete);
  });

  test('burnCaptions handles rotation swap and display-pixel crop without stretching', () async {
    String? executedCommand;
    final outputPath = '${tempDir.path}/output_rot_crop.mp4';

    final service = FfmpegExportService(
      tempDirResolver: () async => tempDir,
      outputValidator: (_) async => true,
      fontDirResolver: () async => null,
      metadataExtractor: (path) async => {
        'resolution': '1920x1080',
        'rotation': 90,
        'duration': const Duration(seconds: 5),
      },
      ffmpegAsyncRunner: (cmd, onComplete, logCb, statCb) async {
        executedCommand = cmd;
        File('$outputPath.part').writeAsStringSync('cropped rotated');
        onComplete(_FakeSession(1, ReturnCode(0)));
      },
    );

    final events = await service
        .burnCaptions(
          videoPath: sampleVideo.path,
          segments: segments,
          style: style,
          outputPath: outputPath,
          videoDuration: const Duration(seconds: 5),
          cropRect: const Rect.fromLTWH(0.0, 0.25, 1.0, 0.5),
          targetMaxResolution: 720,
        )
        .toList();

    // Rotated 1920x1080 -> 1080x1920 display. Crop 50% height -> 1080x960.
    // Capped to 720 short side preserving 1080:960 aspect -> 720x640? No, height 960 < width 1080 -> landscape!
    // Short side is height 960 -> capped to 720 -> width 810.
    expect(executedCommand, contains('crop=1080:960:0:480'));
    expect(executedCommand, contains('scale=810:720:flags=lanczos,setsar=1'));
    expect(events.any((e) => e.resolution == '810x720'), isTrue);
    expect(events.last.state, ExportState.complete);
  });
}
