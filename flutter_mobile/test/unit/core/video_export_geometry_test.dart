import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:captionary/core/video_export_geometry.dart';

void main() {
  group('VideoExportGeometry', () {
    test('normalizes rotation angles cleanly', () {
      expect(VideoExportGeometry.normalizeRotation(null), 0);
      expect(VideoExportGeometry.normalizeRotation(0), 0);
      expect(VideoExportGeometry.normalizeRotation(90), 90);
      expect(VideoExportGeometry.normalizeRotation(-90), 270);
      expect(VideoExportGeometry.normalizeRotation(270), 270);
      expect(VideoExportGeometry.normalizeRotation(180), 180);
      expect(VideoExportGeometry.normalizeRotation(360), 0);
    });

    test('extracts rotation from tags.rotate and side_data_list', () {
      expect(
        VideoExportGeometry.extractRotationFromStreamProperties({
          'tags': {'rotate': '90'},
        }),
        90,
      );
      expect(
        VideoExportGeometry.extractRotationFromStreamProperties({
          'side_data_list': [
            {'rotation': -90},
          ],
        }),
        270,
      );
      expect(
        VideoExportGeometry.extractRotationFromStreamProperties({}),
        0,
      );
    });

    test('swaps display dimensions on 90/270 degree rotation', () {
      final geo = VideoExportGeometry.resolve(
        sourceWidth: 1920,
        sourceHeight: 1080,
        rotationDegrees: 90,
        targetMaxResolution: 720,
      );

      expect(geo.displayWidth, 1080);
      expect(geo.displayHeight, 1920);
      expect(geo.outWidth, 720);
      expect(geo.outHeight, 1280);
      expect(geo.scaleFilter, 'scale=720:1280:flags=lanczos,setsar=1');
    });

    test('enforces 1080p cap on 4K landscape and portrait videos', () {
      final landscape = VideoExportGeometry.resolve(
        sourceWidth: 3840,
        sourceHeight: 2160,
        targetMaxResolution: 1080,
      );
      expect(landscape.outWidth, 1920);
      expect(landscape.outHeight, 1080);
      expect(landscape.needsScale, isTrue);

      final portrait = VideoExportGeometry.resolve(
        sourceWidth: 2160,
        sourceHeight: 3840,
        targetMaxResolution: 1080,
      );
      expect(portrait.outWidth, 1080);
      expect(portrait.outHeight, 1920);
    });

    test(
      'computes crop from display pixels and preserves cropped aspect ratio',
      () {
        // 1920x1080 landscape cropped to centered 9:16 vertical slice.
        const cropWidthNorm = (1080 * 9 / 16) / 1920; // ~0.3164
        const cropLeft = (1.0 - cropWidthNorm) / 2;
        final geo = VideoExportGeometry.resolve(
          sourceWidth: 1920,
          sourceHeight: 1080,
          cropRect: const Rect.fromLTWH(cropLeft, 0.0, cropWidthNorm, 1.0),
          targetMaxResolution: 720,
        );

        expect(geo.hasCrop, isTrue);
        // Crop happens in 1920x1080 display space (not capped 1280x720!).
        expect(geo.cropHeight, 1080);
        expect(geo.cropWidth, inInclusiveRange(606, 608));
        expect(geo.cropX! % 2, 0);
        expect(geo.cropY! % 2, 0);
        // Since cropped width (~608) is already <= 720, do NOT stretch to 1280x720!
        expect(geo.outWidth, geo.cropWidth);
        expect(geo.outHeight, geo.cropHeight);
        expect(geo.scaleFilter, 'setsar=1');
      },
    );

    test('rounds odd dimensions down to even integers for yuv420p', () {
      final geo = VideoExportGeometry.resolve(
        sourceWidth: 1081,
        sourceHeight: 1921,
        targetMaxResolution: 720,
      );
      expect(geo.outWidth % 2, 0);
      expect(geo.outHeight % 2, 0);
    });

    test('ignores full-frame crop rect', () {
      final geo = VideoExportGeometry.resolve(
        sourceWidth: 720,
        sourceHeight: 1280,
        cropRect: const Rect.fromLTWH(0, 0, 1, 1),
        targetMaxResolution: 720,
      );
      expect(geo.hasCrop, isFalse);
      expect(geo.cropFilter, isEmpty);
      expect(geo.scaleFilter, isEmpty);
    });
  });
}
