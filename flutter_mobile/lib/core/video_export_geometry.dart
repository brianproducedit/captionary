import 'dart:ui';

/// Resolved pixel geometry for an FFmpeg video export pipeline.
///
/// Always follows the canonical order:
/// 1. Apply container/stream rotation metadata -> display dimensions.
/// 2. Apply normalized crop rectangle in display pixels (rounded to even).
/// 3. Cap the cropped short side against `targetMaxResolution` (for all tiers),
///    preserving the cropped aspect ratio (rounded to even).
class VideoExportGeometry {
  final int displayWidth;
  final int displayHeight;
  final int rotationDegrees;
  final int? cropWidth;
  final int? cropHeight;
  final int? cropX;
  final int? cropY;
  final int outWidth;
  final int outHeight;

  const VideoExportGeometry({
    required this.displayWidth,
    required this.displayHeight,
    required this.rotationDegrees,
    this.cropWidth,
    this.cropHeight,
    this.cropX,
    this.cropY,
    required this.outWidth,
    required this.outHeight,
  });

  bool get hasCrop =>
      cropWidth != null &&
      cropHeight != null &&
      cropX != null &&
      cropY != null;

  int get workingWidth => cropWidth ?? displayWidth;
  int get workingHeight => cropHeight ?? displayHeight;

  bool get needsScale =>
      outWidth != workingWidth || outHeight != workingHeight;

  String get resolutionString => '${outWidth}x$outHeight';

  /// FFmpeg crop filter expression (without trailing comma), or empty string.
  String get cropFilter =>
      hasCrop ? 'crop=$cropWidth:$cropHeight:$cropX:$cropY' : '';

  /// FFmpeg scale filter expression (with Lanczos + square SAR), or empty string.
  String get scaleFilter => needsScale
      ? 'scale=$outWidth:$outHeight:flags=lanczos,setsar=1'
      : (hasCrop ? 'setsar=1' : '');

  /// Normalizes any integer rotation value to 0, 90, 180, or 270.
  static int normalizeRotation(int? rawDegrees) {
    if (rawDegrees == null) return 0;
    final mod = ((rawDegrees % 360) + 360) % 360;
    if (mod >= 45 && mod < 135) return 90;
    if (mod >= 135 && mod < 225) return 180;
    if (mod >= 225 && mod < 315) return 270;
    return 0;
  }

  /// Extracts rotation degrees (0/90/180/270) from an FFprobe stream object
  /// or a raw properties map, checking both `tags.rotate` and
  /// `side_data_list[].rotation`.
  static int extractRotationFromStreamProperties(
    Map<dynamic, dynamic>? properties,
  ) {
    if (properties == null) return 0;

    final tags = properties['tags'];
    if (tags is Map) {
      final rotateRaw = tags['rotate'];
      final parsed = _parseIntDegrees(rotateRaw);
      if (parsed != null) return normalizeRotation(parsed);
    }

    final sideData = properties['side_data_list'];
    if (sideData is List) {
      for (final entry in sideData) {
        if (entry is Map) {
          final rot = _parseIntDegrees(entry['rotation']);
          if (rot != null) return normalizeRotation(rot);
        }
      }
    }

    final direct = _parseIntDegrees(properties['rotation']);
    if (direct != null) return normalizeRotation(direct);

    return 0;
  }

  static int? _parseIntDegrees(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.round();
    if (value is String) {
      final parsed = double.tryParse(value.trim());
      if (parsed != null) return parsed.round();
    }
    return null;
  }

  static int _roundEven(int value, {int min = 2}) {
    final clamped = value < min ? min : value;
    final even = clamped.isEven ? clamped : clamped - 1;
    return even < min ? min : even;
  }

  static VideoExportGeometry resolve({
    required int sourceWidth,
    required int sourceHeight,
    int rotationDegrees = 0,
    Rect? cropRect,
    int? targetMaxResolution,
  }) {
    final safeSrcW = sourceWidth > 0 ? sourceWidth : 1080;
    final safeSrcH = sourceHeight > 0 ? sourceHeight : 1920;
    final rot = normalizeRotation(rotationDegrees);

    final swap = rot == 90 || rot == 270;
    final displayW = _roundEven(swap ? safeSrcH : safeSrcW);
    final displayH = _roundEven(swap ? safeSrcW : safeSrcH);

    int? cropW;
    int? cropH;
    int? cropX;
    int? cropY;

    if (cropRect != null) {
      final left = cropRect.left.clamp(0.0, 1.0);
      final top = cropRect.top.clamp(0.0, 1.0);
      final right = cropRect.right.clamp(left, 1.0);
      final bottom = cropRect.bottom.clamp(top, 1.0);
      final wNorm = right - left;
      final hNorm = bottom - top;

      final isFullFrame =
          left <= 0.001 && top <= 0.001 && wNorm >= 0.999 && hNorm >= 0.999;

      if (!isFullFrame && wNorm > 0.01 && hNorm > 0.01) {
        final rawX = (left * displayW).round();
        final rawY = (top * displayH).round();
        final rawW = (wNorm * displayW).round();
        final rawH = (hNorm * displayH).round();

        final clampedX = _roundEven(rawX.clamp(0, displayW - 2), min: 0);
        final clampedY = _roundEven(rawY.clamp(0, displayH - 2), min: 0);
        final maxW = displayW - clampedX;
        final maxH = displayH - clampedY;

        cropW = _roundEven(rawW.clamp(16, maxW), min: 2);
        cropH = _roundEven(rawH.clamp(16, maxH), min: 2);
        if (cropW > maxW) cropW = _roundEven(maxW, min: 2);
        if (cropH > maxH) cropH = _roundEven(maxH, min: 2);
        cropX = clampedX;
        cropY = clampedY;
      }
    }

    final workingW = cropW ?? displayW;
    final workingH = cropH ?? displayH;

    int outW = workingW;
    int outH = workingH;

    if (targetMaxResolution != null && targetMaxResolution > 0) {
      final maxShort = _roundEven(targetMaxResolution);
      final shortSide = workingW <= workingH ? workingW : workingH;

      if (shortSide > maxShort) {
        if (workingW <= workingH) {
          // Portrait or square: cap width, preserve cropped aspect ratio
          outW = maxShort;
          outH = _roundEven(((workingH * maxShort) / workingW).round());
        } else {
          // Landscape: cap height, preserve cropped aspect ratio
          outH = maxShort;
          outW = _roundEven(((workingW * maxShort) / workingH).round());
        }
      }
    }

    return VideoExportGeometry(
      displayWidth: displayW,
      displayHeight: displayH,
      rotationDegrees: rot,
      cropWidth: cropW,
      cropHeight: cropH,
      cropX: cropX,
      cropY: cropY,
      outWidth: outW,
      outHeight: outH,
    );
  }
}
