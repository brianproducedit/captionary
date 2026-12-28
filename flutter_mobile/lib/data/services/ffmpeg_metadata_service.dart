import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/media_information_session.dart';

import '../../core/video_export_geometry.dart';

class FFmpegMetadataService {
  Future<Map<String, dynamic>?> extractMetadata(String filePath) async {
    final MediaInformationSession session =
        await FFprobeKit.getMediaInformation(filePath);
    final information = session.getMediaInformation();

    if (information == null) {
      return null;
    }

    final streams = information.getStreams();
    // `resolution` is rotation-adjusted display dimensions for UI display.
    // `rawResolution` preserves unrotated stream dimensions for pipelines
    // like `VideoExportGeometry.resolve` that apply rotation themselves.
    String resolution = 'Unknown';
    String rawResolution = 'Unknown';
    int rotationDegrees = 0;
    if (streams.isNotEmpty) {
      for (final stream in streams) {
        if (stream.getType() == 'video') {
          final width = stream.getWidth();
          final height = stream.getHeight();
          rotationDegrees =
              VideoExportGeometry.extractRotationFromStreamProperties(
                stream.getAllProperties(),
              );
          if (width != null && height != null) {
            rawResolution = '${width}x$height';
            final swap = rotationDegrees == 90 || rotationDegrees == 270;
            final displayW = swap ? height : width;
            final displayH = swap ? width : height;
            resolution = '${displayW}x$displayH';
          }
          break;
        }
      }
    }

    final durationStr = information.getDuration();
    Duration duration = Duration.zero;
    if (durationStr != null) {
      try {
        final seconds = double.parse(durationStr);
        duration = Duration(milliseconds: (seconds * 1000).round());
      } catch (_) {}
    }

    int fileSizeBytes = 0;
    try {
      final sizeStr = information.getSize();
      if (sizeStr != null) {
        fileSizeBytes = int.parse(sizeStr);
      } else {
        fileSizeBytes = await File(filePath).length();
      }
    } catch (_) {}

    return {
      'duration': duration,
      'resolution': resolution,
      'rawResolution': rawResolution,
      'rotation': rotationDegrees,
      'sizeBytes': fileSizeBytes,
    };
  }
}
