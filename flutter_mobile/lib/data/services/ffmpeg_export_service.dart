import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit_config.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:ffmpeg_kit_flutter_new/statistics.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';

import '../../core/async_lock.dart';
import '../../core/ass_file_writer.dart';
import '../../core/caption_export.dart';
import '../../core/caption_layout_spec.dart';
import '../../core/performance_logger.dart';
import '../../core/video_export_geometry.dart';
import '../../core/watermark_renderer.dart';
import '../models/caption_style.dart';
import '../models/export_job.dart';
import '../models/subtitle_segment.dart';
import 'export_service.dart';
import 'media_scanner_service.dart';

typedef FFmpegAsyncRunner = Future<void> Function(
  String command,
  void Function(FFmpegSession session) completeCallback,
  dynamic logCallback,
  void Function(Statistics statistics)? statisticsCallback,
);

typedef VideoMetadataExtractor = Future<Map<String, dynamic>?> Function(
  String videoPath,
);
typedef ExportOutputValidator = Future<bool> Function(String videoPath);

typedef FontDirectoryResolver = Future<String?> Function();
typedef LogoPathResolver = Future<String?> Function();
typedef TempDirectoryResolver = Future<Directory> Function();
typedef FFmpegCancelRunner = Future<void> Function([int? sessionId]);
typedef WatermarkBadgeFileResolver = Future<String?> Function({
  required Directory tempDir,
  required int outWidth,
  required int outHeight,
  required WatermarkLayout layout,
  required String jobId,
});

class FfmpegExportService implements ExportService {
  /// Concurrency lock to enforce strictly one heavy FFmpeg job at a time.
  static final AsyncLock _heavyJobLock = AsyncLock();

  /// Visible for testing whether the heavy job lock is held.
  @visibleForTesting
  static bool get isHeavyJobRunning => _heavyJobLock.isLocked;

  final FFmpegAsyncRunner? ffmpegAsyncRunner;
  final VideoMetadataExtractor? metadataExtractor;
  final ExportOutputValidator? outputValidator;
  final FontDirectoryResolver? fontDirResolver;
  final LogoPathResolver? logoPathResolver;
  final TempDirectoryResolver? tempDirResolver;
  final FFmpegCancelRunner? cancelRunner;
  final WatermarkBadgeFileResolver? watermarkBadgeResolver;
  final String preferredVideoCodec;

  FFmpegSession? _activeSession;
  int? _activeSessionId;
  bool _cancelRequested = false;
  String? _lastFfmpegError;

  FfmpegExportService({
    this.ffmpegAsyncRunner,
    this.metadataExtractor,
    this.outputValidator,
    this.fontDirResolver,
    this.logoPathResolver,
    this.tempDirResolver,
    this.cancelRunner,
    this.watermarkBadgeResolver,
    this.preferredVideoCodec = 'libx264',
  });

  @override
  Future<String> exportSRT(List<SubtitleSegment> segments) async {
    return CaptionExport.srt(segments);
  }

  @override
  Future<String> exportVTT(List<SubtitleSegment> segments) async {
    return CaptionExport.vtt(segments);
  }

  @override
  Future<String> exportASS(
    List<SubtitleSegment> segments, {
    CaptionStyle? style,
  }) async {
    return CaptionExport.ass(segments, style: style);
  }

  @override
  Future<void> cancel() async {
    _cancelRequested = true;
    try {
      if (cancelRunner != null) {
        await cancelRunner!(_activeSessionId);
      } else if (_activeSessionId != null) {
        await FFmpegKit.cancel(_activeSessionId);
      } else if (_activeSession != null) {
        await _activeSession!.cancel();
      } else {
        await FFmpegKit.cancel();
      }
    } catch (e) {
      debugPrint('FfmpegExportService: cancel error: $e');
    }
  }

  @override
  Stream<ExportJob> burnCaptions({
    required String videoPath,
    required List<SubtitleSegment> segments,
    required CaptionStyle style,
    required String outputPath,
    required Duration videoDuration,
    bool includeWatermark = false,
    int targetMaxResolution = 720,
    int? videoBitrateKbps,
    Duration? trimStart,
    Duration? trimEnd,
    Rect? cropRect,
  }) {
    final StreamController<ExportJob> controller =
        StreamController<ExportJob>();

    _executeBurn(
      videoPath: videoPath,
      segments: segments,
      style: style,
      outputPath: outputPath,
      videoDuration: videoDuration,
      controller: controller,
      includeWatermark: includeWatermark,
      targetMaxResolution: targetMaxResolution,
      videoBitrateKbps: videoBitrateKbps,
      trimStart: trimStart,
      trimEnd: trimEnd,
      cropRect: cropRect,
    );

    return controller.stream;
  }

  /// Escapes a filesystem path for inclusion in FFmpeg `-vf` filter arguments.
  ///
  /// Replaces backward slashes with forward slashes, escapes colons (`:` -> `\:`),
  /// and escapes single quotes (`'` -> `\'`).
  static String escapeFilterPath(String path) {
    return path
        .replaceAll(r'\', '/')
        .replaceAll(':', r'\:')
        .replaceAll("'", r"\'");
  }

  /// Safely wraps a filesystem path for FFmpegKit string command parsing.
  static String quoteCommandPath(String path) {
    final escaped = path
        .replaceAll(r'\', r'\\')
        .replaceAll('"', r'\"')
        .replaceAll(r'$', r'\$')
        .replaceAll('`', r'\`');
    return '"$escaped"';
  }

  /// Builds a rich `force_style` string for the SRT fallback path so colors,
  /// alignment, scaled font size, outline, shadow and background box carry over.
  static String buildSrtForceStyle({
    required CaptionStyle style,
    required int outWidth,
    required int outHeight,
  }) {
    final spec = CaptionLayoutSpec.fromStyle(
      style,
      canvasWidth: outWidth.toDouble(),
      canvasHeight: outHeight.toDouble(),
    );
    final hasBox = style.boxOpacity > 0.001;
    final bool isWordAnim = CaptionLayoutSpec.isWordHighlightAnimation(
      style.animationType,
    );
    final Color primaryFill = isWordAnim
        ? CaptionLayoutSpec.baseTextColor
        : style.accentColor;
    final String primaryColour = AssFileWriter.colorToAss(primaryFill);
    final String outlineColour = hasBox
        ? AssFileWriter.colorToAss(
            CaptionLayoutSpec.boxBaseColor,
            opacityOverride: style.boxOpacity,
          )
        : AssFileWriter.colorToAss(style.outlineColor);
    final String backColour = style.shadowBlur > 0
        ? AssFileWriter.colorToAss(style.shadowColor, opacityOverride: 0.85)
        : '&HFF000000';
    final int borderStyle = hasBox ? 3 : 1;
    final double outline = hasBox
        ? spec.paddingV.clamp(2.0, 48.0)
        : (spec.outlineWidth > 0 ? spec.outlineWidth : 0.0);
    final double shadow = spec.shadowDepth > 0 ? spec.shadowDepth : 0.0;
    // libass ignores MarginV for mid-row alignments (4/5/6). Map custom Y
    // positions to top-row (7/8/9) or bottom-row (1/2/3) so vertical offset
    // actually takes effect on the SRT fallback path.
    final double centerY = CaptionLayoutSpec.normalizedCenterY(
      style.position,
      style.customY,
    );
    final int alignment;
    final int marginV;
    if (style.position == SubtitlePosition.custom) {
      if (centerY < 0.5) {
        alignment = AssFileWriter.assAlignment(
          SubtitlePosition.top,
          style.textAlign,
        );
        marginV = (outHeight * centerY).round().clamp(8, outHeight - 24);
      } else {
        alignment = AssFileWriter.assAlignment(
          SubtitlePosition.bottom,
          style.textAlign,
        );
        marginV = (outHeight * (1.0 - centerY)).round().clamp(
          8,
          outHeight - 24,
        );
      }
    } else {
      alignment = AssFileWriter.assAlignment(style.position, style.textAlign);
      marginV = switch (style.position) {
        SubtitlePosition.top => spec.marginTop.round().clamp(8, outHeight ~/ 4),
        SubtitlePosition.bottom =>
          ((outHeight * 0.05) + spec.marginBottom).round().clamp(
            8,
            outHeight ~/ 3,
          ),
        SubtitlePosition.center => 0,
        SubtitlePosition.custom => 0,
      };
    }
    final int marginLR = spec.marginH.round().clamp(12, outWidth ~/ 4);
    final int fontSizePx = spec.fontSize.round().clamp(8, 360);

    final parts = <String>[
      'FontName=${CaptionStyle.fontFamily}',
      'FontSize=$fontSizePx',
      'Bold=-1',
      'PrimaryColour=$primaryColour',
      'OutlineColour=$outlineColour',
      'BackColour=$backColour',
      'BorderStyle=$borderStyle',
      'Outline=${outline.toStringAsFixed(1)}',
      'Shadow=${shadow.toStringAsFixed(1)}',
      'Alignment=$alignment',
      'MarginL=$marginLR',
      'MarginR=$marginLR',
      'MarginV=$marginV',
    ];
    // Commas inside filter options must be escaped in FFmpeg filtergraph.
    return parts.join(r'\,');
  }

  Future<void> _executeBurn({
    required String videoPath,
    required List<SubtitleSegment> segments,
    required CaptionStyle style,
    required String outputPath,
    required Duration videoDuration,
    required StreamController<ExportJob> controller,
    bool includeWatermark = false,
    int targetMaxResolution = 720,
    int? videoBitrateKbps,
    Duration? trimStart,
    Duration? trimEnd,
    Rect? cropRect,
  }) async {
    await _heavyJobLock.acquire();
    File? generatedBadgeFile;
    try {
      _cancelRequested = false;
      final jobId = DateTime.now().millisecondsSinceEpoch.toString();
      final sourceName = p.basename(videoPath);

      PerformanceLogger.recordCheckpoint(
        'burn-in',
        metadata: {'phase': 'start', 'video': sourceName},
      );

      // Initial Job state
      var job = ExportJob(
        id: jobId,
        sourceFileName: sourceName,
        outputFileName: outputPath,
        state: ExportState.encoding,
        progress: 0.0,
        resolution: 'Resolving…',
        codec: preferredVideoCodec,
        bitrateMbps: 0,
        estimatedTimeRemaining: const Duration(seconds: 30),
        outputSizeBytes: 0,
        hardwareAcceleration: true,
      );

      // Guard 1: Reject identical input and output paths
      try {
        final canonicalIn = p.canonicalize(videoPath);
        final canonicalOut = p.canonicalize(outputPath);
        if (canonicalIn == canonicalOut) {
          controller.add(
            job.copyWith(
              state: ExportState.error,
              fallbackReason:
                  'Output path cannot be identical to input video path.',
            ),
          );
          controller.close();
          return;
        }
      } catch (_) {
        if (videoPath == outputPath) {
          controller.add(
            job.copyWith(
              state: ExportState.error,
              fallbackReason:
                  'Output path cannot be identical to input video path.',
            ),
          );
          controller.close();
          return;
        }
      }

      // Guard 2: Source video must exist
      if (!File(videoPath).existsSync()) {
        controller.add(
          job.copyWith(
            state: ExportState.error,
            fallbackReason: 'Source video file does not exist: $videoPath',
          ),
        );
        controller.close();
        return;
      }

      _lastFfmpegError = null;
      controller.add(job);

      // Resolve directories and files
      final Directory tempDir = tempDirResolver != null
          ? await tempDirResolver!()
          : await getTemporaryDirectory();

      final partOutputPath = '$outputPath.part';
      final partFile = File(partOutputPath);
      final finalOutputFile = File(outputPath);

      // Ensure destination directory exists
      try {
        final parentDir = finalOutputFile.parent;
        if (!parentDir.existsSync()) {
          parentDir.createSync(recursive: true);
        }
      } catch (_) {}

      // Clean up any stale .part file from previous failed run
      if (partFile.existsSync()) {
        try {
          partFile.deleteSync();
        } catch (_) {}
      }

      // Resolve raw dimensions, rotation metadata and duration from probe.
      int rawWidth = 1080;
      int rawHeight = 1920;
      int rotationDegrees = 0;
      var resolvedDuration = videoDuration;

      try {
        final meta = metadataExtractor != null
            ? await metadataExtractor!(videoPath)
            : await _extractMetadata(videoPath);

        if (meta != null) {
          final res = meta['resolution'] as String?;
          if (res != null && res.contains('x') && res != 'Unknown') {
            final parts = res.split('x');
            rawWidth = int.tryParse(parts[0]) ?? 1080;
            rawHeight = int.tryParse(parts[1]) ?? 1920;
          }
          final rot = meta['rotation'];
          if (rot is int) {
            rotationDegrees = rot;
          }
          final dur = meta['duration'] as Duration?;
          if (dur != null && dur > Duration.zero) {
            resolvedDuration = dur;
          }
        }
      } catch (e) {
        debugPrint('FfmpegExportService: Metadata extraction failed: $e');
      }

      // Resolve canonical geometry: rotation -> crop in display pixels -> aspect-preserving scale cap.
      final geometry = VideoExportGeometry.resolve(
        sourceWidth: rawWidth,
        sourceHeight: rawHeight,
        rotationDegrees: rotationDegrees,
        cropRect: cropRect,
        targetMaxResolution: targetMaxResolution,
      );
      final outWidth = geometry.outWidth;
      final outHeight = geometry.outHeight;

      job = job.copyWith(resolution: geometry.resolutionString);
      controller.add(job);

      // Prepare font directory (Lexend) for libass/subtitles on Android & mobile.
      final String? fontsDir = fontDirResolver != null
          ? await fontDirResolver!()
          : await _ensureFontExtracted(tempDir);

      if (fontsDir != null && fontsDir.isNotEmpty) {
        try {
          await FFmpegKitConfig.setFontDirectoryList(
            [fontsDir, '/system/fonts'],
            {'Lexend': 'Lexend-VariableFont_wght.ttf'},
          );
        } catch (e) {
          debugPrint('FfmpegExportService: setFontDirectoryList error: $e');
        }
      }

      // Prepare unified crisp watermark badge (or fallback to raw logo + offset ASS text).
      final WatermarkLayout wmLayout = WatermarkLayout.compute(
        outWidth: outWidth,
        outHeight: outHeight,
        captionPosition: style.position,
        captionAlign: style.textAlign,
      );

      String? badgePath;
      String? rawLogoPath;
      if (includeWatermark) {
        if (watermarkBadgeResolver != null) {
          badgePath = await watermarkBadgeResolver!(
            tempDir: tempDir,
            outWidth: outWidth,
            outHeight: outHeight,
            layout: wmLayout,
            jobId: jobId,
          );
        } else if (logoPathResolver == null) {
          badgePath = await _renderWatermarkBadge(
            tempDir: tempDir,
            outWidth: outWidth,
            outHeight: outHeight,
            layout: wmLayout,
            jobId: jobId,
          );
          if (badgePath != null) {
            generatedBadgeFile = File(badgePath);
          }
        }

        if (badgePath == null || !File(badgePath).existsSync()) {
          badgePath = null;
          rawLogoPath = logoPathResolver != null
              ? await logoPathResolver!()
              : await _ensureLogoExtracted(tempDir);
        }
      }

      final bool hasUnifiedBadge =
          badgePath != null && File(badgePath).existsSync();
      final bool hasFallbackLogo =
          !hasUnifiedBadge &&
          rawLogoPath != null &&
          File(rawLogoPath).existsSync();
      final String? overlayPath = hasUnifiedBadge
          ? badgePath
          : (hasFallbackLogo ? rawLogoPath : null);
      final bool hasOverlay = overlayPath != null;

      // Handle trim range and subtitle alignment.
      final effectiveStart = trimStart ?? Duration.zero;
      final effectiveEnd = (trimEnd != null && trimEnd <= resolvedDuration)
          ? trimEnd
          : resolvedDuration;
      final isTrimmed =
          effectiveStart > Duration.zero ||
          (trimEnd != null && trimEnd < resolvedDuration);
      if (isTrimmed) {
        resolvedDuration = (effectiveEnd - effectiveStart).isNegative
            ? Duration.zero
            : (effectiveEnd - effectiveStart);
      }

      final List<SubtitleSegment> exportSegments;
      if (isTrimmed) {
        exportSegments = [];
        for (final seg in segments) {
          if (seg.endTime <= effectiveStart || seg.startTime >= effectiveEnd) {
            continue;
          }
          final clampedStart = seg.startTime < effectiveStart
              ? Duration.zero
              : seg.startTime - effectiveStart;
          final clampedEnd = seg.endTime > effectiveEnd
              ? resolvedDuration
              : seg.endTime - effectiveStart;
          if (clampedEnd > clampedStart) {
            exportSegments.add(
              seg.copyWith(startTime: clampedStart, endTime: clampedEnd),
            );
          }
        }
      } else {
        exportSegments = segments;
      }

      // Use -ss + -t for predictable trimmed duration aligned with subtitle offsets.
      final trimInputArg = isTrimmed
          ? '-ss ${effectiveStart.inMilliseconds / 1000.0} -t ${resolvedDuration.inMilliseconds / 1000.0} '
          : '';

      final preSubtitleFilters = <String>[
        if (geometry.cropFilter.isNotEmpty) geometry.cropFilter,
        if (geometry.scaleFilter.isNotEmpty) geometry.scaleFilter,
      ];
      final preFilterPrefix = preSubtitleFilters.isNotEmpty
          ? '${preSubtitleFilters.join(',')},'
          : '';

      final bitrateArg = videoBitrateKbps != null
          ? ' -b:v ${videoBitrateKbps}k'
          : '';
      final quotedVideo = quoteCommandPath(videoPath);
      final quotedOutput = quoteCommandPath(partOutputPath);
      final overlayFilterExpr = hasUnifiedBadge
          ? '[1:v]format=rgba[logo];[vsub][logo]${wmLayout.ffmpegOverlayExpr}[vout]'
          : '[1:v]scale=${wmLayout.logoSize}:${wmLayout.logoSize}:flags=lanczos:force_original_aspect_ratio=decrease,format=rgba,colorchannelmixer=aa=0.90[logo];[vsub][logo]${wmLayout.ffmpegOverlayExpr}[vout]';

      // Attempt 1: ASS burn-in
      final assFile = File('${tempDir.path}/subs_$jobId.ass');
      final srtFile = File('${tempDir.path}/subs_$jobId.srt');

      try {
        // Only emit ASS text watermark if we are NOT already using the unified pill badge.
        final assContent = AssFileWriter.generate(
          segments: exportSegments,
          style: style,
          playResX: outWidth,
          playResY: outHeight,
          showWatermark: includeWatermark && !hasUnifiedBadge,
          watermarkText: WatermarkRenderer.defaultLabel,
          videoDuration: resolvedDuration,
          watermarkLayout: wmLayout,
        );
        await assFile.writeAsString(assContent);

        final escapedAssPath = escapeFilterPath(assFile.path);
        final baseAssFilter = fontsDir != null && fontsDir.isNotEmpty
            ? "ass='$escapedAssPath':fontsdir='${escapeFilterPath(fontsDir)}'"
            : "ass='$escapedAssPath'";

        final String command;
        if (hasOverlay) {
          final quotedOverlay = quoteCommandPath(overlayPath);
          final filterComplex =
              '[0:v]$preFilterPrefix$baseAssFilter[vsub];$overlayFilterExpr';
          command =
              '-y $trimInputArg-i $quotedVideo -i $quotedOverlay -filter_complex "$filterComplex" -map "[vout]" -map 0:a? -c:v $preferredVideoCodec$bitrateArg -pix_fmt yuv420p -c:a aac -b:a 192k -movflags +faststart -f mp4 $quotedOutput';
        } else {
          final filterString = '$preFilterPrefix$baseAssFilter';
          command =
              '-y $trimInputArg-i $quotedVideo -vf "$filterString" -map 0:a? -c:v $preferredVideoCodec$bitrateArg -pix_fmt yuv420p -c:a aac -b:a 192k -movflags +faststart -f mp4 $quotedOutput';
        }

        final success = await _runFfmpeg(
          command: command,
          job: job,
          videoDuration: resolvedDuration,
          partFile: partFile,
          finalFile: finalOutputFile,
          controller: controller,
        );

        if (success) {
          _safeDelete(assFile);
          controller.close();
          return;
        }
      } catch (e) {
        debugPrint('FfmpegExportService: ASS burn-in attempt error: $e');
      } finally {
        _safeDelete(assFile);
      }

      if (_cancelRequested) {
        _cleanupPart(partFile);
        controller.add(job.copyWith(state: ExportState.cancelled));
        controller.close();
        return;
      }

      // Attempt 2: Fallback to SRT burn-in with rich force_style + mpeg4 codec fallback.
      debugPrint(
        'FfmpegExportService: ASS burn-in failed; falling back to SRT burn-in with user-visible reason.',
      );
      job = job.copyWith(
        fallbackReason:
            'Styled ASS filter unavailable; fell back to styled SRT captions.',
      );
      controller.add(job);

      try {
        final srtContent = CaptionExport.srt(exportSegments);
        await srtFile.writeAsString(srtContent);

        final escapedSrtPath = escapeFilterPath(srtFile.path);
        final forceStyle = buildSrtForceStyle(
          style: style,
          outWidth: outWidth,
          outHeight: outHeight,
        );
        final baseSubtitlesFilter = fontsDir != null && fontsDir.isNotEmpty
            ? "subtitles='$escapedSrtPath':force_style='$forceStyle':fontsdir='${escapeFilterPath(fontsDir)}'"
            : "subtitles='$escapedSrtPath':force_style='$forceStyle'";

        // Actually fall back to mpeg4 when preferred libx264 fails.
        final videoCodec = preferredVideoCodec == 'libx264'
            ? 'mpeg4'
            : preferredVideoCodec;
        final String srtCommand;
        if (hasOverlay) {
          final quotedOverlay = quoteCommandPath(overlayPath);
          final filterComplex =
              '[0:v]$preFilterPrefix$baseSubtitlesFilter[vsub];$overlayFilterExpr';
          srtCommand =
              '-y $trimInputArg-i $quotedVideo -i $quotedOverlay -filter_complex "$filterComplex" -map "[vout]" -map 0:a? -c:v $videoCodec$bitrateArg -pix_fmt yuv420p -c:a aac -b:a 192k -movflags +faststart -f mp4 $quotedOutput';
        } else {
          srtCommand =
              '-y $trimInputArg-i $quotedVideo -vf "$preFilterPrefix$baseSubtitlesFilter" -map 0:a? -c:v $videoCodec$bitrateArg -pix_fmt yuv420p -c:a aac -b:a 192k -movflags +faststart -f mp4 $quotedOutput';
        }

        final success = await _runFfmpeg(
          command: srtCommand,
          job: job.copyWith(codec: videoCodec),
          videoDuration: resolvedDuration,
          partFile: partFile,
          finalFile: finalOutputFile,
          controller: controller,
        );

        if (success) {
          controller.close();
          return;
        }
      } catch (e) {
        debugPrint('FfmpegExportService: SRT fallback failed: $e');
      } finally {
        _safeDelete(srtFile);
      }

      // Both attempts failed or canceled
      _cleanupPart(partFile);
      if (_cancelRequested) {
        controller.add(job.copyWith(state: ExportState.cancelled));
      } else {
        final errorMsg =
            (_lastFfmpegError != null && _lastFfmpegError!.isNotEmpty)
            ? 'Export failed: $_lastFfmpegError'
            : 'An error occurred during video processing.';
        controller.add(
          job.copyWith(state: ExportState.error, fallbackReason: errorMsg),
        );
      }
      controller.close();
    } finally {
      if (generatedBadgeFile != null) {
        _safeDelete(generatedBadgeFile);
      }
      _heavyJobLock.release();
    }
  }

  Future<bool> _runFfmpeg({
    required String command,
    required ExportJob job,
    required Duration videoDuration,
    required File partFile,
    required File finalFile,
    required StreamController<ExportJob> controller,
  }) async {
    final completer = Completer<bool>();

    void onComplete(FFmpegSession session) async {
      _activeSession = null;
      _activeSessionId = null;
      final ReturnCode? returnCode = await session.getReturnCode();

      if (_cancelRequested || ReturnCode.isCancel(returnCode)) {
        _cleanupPart(partFile);
        PerformanceLogger.recordCheckpoint(
          'burn-in',
          metadata: {'phase': 'complete', 'success': false, 'cancelled': true},
        );
        completer.complete(false);
        return;
      }

      if (ReturnCode.isSuccess(returnCode) && partFile.existsSync()) {
        try {
          final hasVideoStream = outputValidator != null
              ? await outputValidator!(partFile.path)
              : await _hasVideoStream(partFile.path);
          if (!hasVideoStream) {
            _lastFfmpegError =
                'Export output does not contain a decodable video stream.';
            debugPrint(
              'FfmpegExportService: $_lastFfmpegError '
              'path=${partFile.path} returnCode=$returnCode command=$command',
            );
            _cleanupPart(partFile);
            completer.complete(false);
            return;
          }
          final lowerPath = partFile.path.toLowerCase();
          if (lowerPath.endsWith('.wav') ||
              lowerPath.endsWith('.mp3') ||
              lowerPath.endsWith('.m4a') ||
              lowerPath.endsWith('.aac')) {
            _lastFfmpegError =
                'Export produced an audio-only file instead of a video.';
            debugPrint(
              'FfmpegExportService: $_lastFfmpegError path=${partFile.path}',
            );
            _cleanupPart(partFile);
            completer.complete(false);
            return;
          }

          // Atomic rename from .part to final output
          if (finalFile.existsSync()) {
            finalFile.deleteSync();
          }
          partFile.renameSync(finalFile.path);
          MediaScannerService.scanFile(finalFile.path);

          final int size = finalFile.existsSync() ? finalFile.lengthSync() : 0;
          controller.add(
            job.copyWith(
              state: ExportState.complete,
              progress: 1.0,
              outputSizeBytes: size,
              estimatedTimeRemaining: Duration.zero,
            ),
          );
          PerformanceLogger.recordCheckpoint(
            'burn-in',
            metadata: {
              'phase': 'complete',
              'success': true,
              'outputBytes': size,
            },
          );
          completer.complete(true);
          return;
        } catch (e) {
          debugPrint('FfmpegExportService: Atomic rename failed: $e');
          _cleanupPart(partFile);
          PerformanceLogger.recordCheckpoint(
            'burn-in',
            metadata: {'phase': 'complete', 'success': false, 'error': '$e'},
          );
          completer.complete(false);
          return;
        }
      }

      if (!ReturnCode.isSuccess(returnCode)) {
        try {
          final logs = await session.getAllLogsAsString();
          final failStackTrace = await session.getFailStackTrace();
          debugPrint(
            'FfmpegExportService: FFmpeg failed with returnCode $returnCode',
          );
          debugPrint('FfmpegExportService: Command: $command');
          debugPrint('FfmpegExportService: Logs: $logs');
          if (failStackTrace != null) {
            debugPrint(
              'FfmpegExportService: Fail stack trace: $failStackTrace',
            );
          }
          if (logs != null && logs.trim().isNotEmpty) {
            final lines = logs.trim().split('\n');
            _lastFfmpegError = lines.lastWhere(
              (line) => line.trim().isNotEmpty,
              orElse: () => '',
            );
          }
        } catch (_) {}
      }

      _cleanupPart(partFile);
      PerformanceLogger.recordCheckpoint(
        'burn-in',
        metadata: {'phase': 'complete', 'success': false},
      );
      completer.complete(false);
    }

    void onStatistics(Statistics statistics) {
      final timeMs = statistics.getTime();
      if (timeMs > 0 && videoDuration.inMilliseconds > 0) {
        double progress = timeMs / videoDuration.inMilliseconds;
        if (progress > 1.0) progress = 1.0;

        final double speed = statistics.getSpeed();
        final int remainingMs = (speed > 0)
            ? ((videoDuration.inMilliseconds - timeMs) / speed).round()
            : 0;

        controller.add(
          job.copyWith(
            progress: progress,
            outputSizeBytes: statistics.getSize(),
            bitrateMbps: (statistics.getBitrate() / 1000).round(),
            estimatedTimeRemaining: Duration(
              milliseconds: remainingMs.clamp(0, 3600000),
            ),
          ),
        );
      }
    }

    try {
      if (ffmpegAsyncRunner != null) {
        await ffmpegAsyncRunner!(command, onComplete, null, onStatistics);
      } else {
        // Capture session immediately so cancel() targets this exact job ID.
        final session = await FFmpegKit.executeAsync(
          command,
          onComplete,
          null,
          onStatistics,
        );
        _activeSession = session;
        _activeSessionId = session.getSessionId();
      }
      return await completer.future;
    } catch (e) {
      debugPrint('FfmpegExportService: Execution runner threw: $e');
      _cleanupPart(partFile);
      return false;
    }
  }

  Future<bool> _hasVideoStream(String filePath) async {
    try {
      final session = await FFprobeKit.getMediaInformation(filePath);
      final information = session.getMediaInformation();
      return information?.getStreams().any(
            (stream) =>
                stream.getType() == 'video' &&
                (stream.getWidth() ?? 0) > 0 &&
                (stream.getHeight() ?? 0) > 0,
          ) ??
          false;
    } catch (e) {
      debugPrint('FfmpegExportService: Could not validate export: $e');
      return false;
    }
  }

  Future<String?> _ensureFontExtracted(Directory tempDir) async {
    try {
      final fontsDir = Directory('${tempDir.path}/fonts');
      if (!fontsDir.existsSync()) {
        fontsDir.createSync(recursive: true);
      }
      final fontFile = File('${fontsDir.path}/Lexend-VariableFont_wght.ttf');
      if (fontFile.existsSync() && fontFile.lengthSync() > 0) {
        return fontsDir.path;
      }

      final ByteData data = await rootBundle.load(
        'assets/fonts/Lexend-VariableFont_wght.ttf',
      );
      final List<int> bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      await fontFile.writeAsBytes(bytes, flush: true);
      return fontsDir.path;
    } catch (e) {
      debugPrint('FfmpegExportService: Could not extract font asset: $e');
      return null;
    }
  }

  Future<String?> _ensureLogoExtracted(Directory tempDir) async {
    try {
      final logoFile = File('${tempDir.path}/captionary_logo.png');
      if (logoFile.existsSync() && logoFile.lengthSync() > 0) {
        return logoFile.path;
      }

      final ByteData data = await rootBundle.load(
        'assets/images/captionary_logo.png',
      );
      final List<int> bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      await logoFile.writeAsBytes(bytes, flush: true);
      return logoFile.path;
    } catch (e) {
      debugPrint('FfmpegExportService: Could not extract logo asset: $e');
      return null;
    }
  }

  Future<String?> _renderWatermarkBadge({
    required Directory tempDir,
    required int outWidth,
    required int outHeight,
    required WatermarkLayout layout,
    required String jobId,
  }) async {
    try {
      Uint8List? logoBytes;
      try {
        final ByteData data = await rootBundle.load(
          'assets/images/captionary_logo.png',
        );
        logoBytes = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
      } catch (_) {}

      final badgeBytes = await WatermarkRenderer.renderBadgePng(
        outWidth: outWidth,
        outHeight: outHeight,
        layout: layout,
        logoBytes: logoBytes,
      );
      if (badgeBytes == null || badgeBytes.isEmpty) return null;

      final badgeFile = File('${tempDir.path}/watermark_badge_$jobId.png');
      await badgeFile.writeAsBytes(badgeBytes, flush: true);
      return badgeFile.path;
    } catch (e) {
      debugPrint('FfmpegExportService: Could not render watermark badge: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> _extractMetadata(String filePath) async {
    try {
      final session = await FFprobeKit.getMediaInformation(filePath);
      final information = session.getMediaInformation();
      if (information == null) return null;

      String resolution = 'Unknown';
      int rotationDegrees = 0;
      for (final stream in information.getStreams()) {
        if (stream.getType() == 'video') {
          final width = stream.getWidth();
          final height = stream.getHeight();
          rotationDegrees =
              VideoExportGeometry.extractRotationFromStreamProperties(
                stream.getAllProperties(),
              );
          if (width != null && height != null) {
            resolution = '${width}x$height';
          }
          break;
        }
      }

      final durationStr = information.getDuration();
      Duration duration = Duration.zero;
      if (durationStr != null) {
        final sec = double.tryParse(durationStr);
        if (sec != null) {
          duration = Duration(milliseconds: (sec * 1000).round());
        }
      }

      return {
        'resolution': resolution,
        'rotation': rotationDegrees,
        'duration': duration,
      };
    } catch (_) {
      return null;
    }
  }

  void _cleanupPart(File partFile) {
    try {
      if (partFile.existsSync()) {
        partFile.deleteSync();
      }
    } catch (_) {}
  }

  void _safeDelete(File file) {
    try {
      if (file.existsSync()) {
        file.deleteSync();
      }
    } catch (_) {}
  }
}
