import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:captionary/data/models/subtitle_segment.dart';
import 'package:captionary/providers/subtitle_provider.dart';
import 'package:captionary/screens/studio_screen.dart';

void main() {
  Widget buildTestWidget({List<SubtitleSegment>? initialSubtitles}) {
    return ProviderScope(
      overrides: [
        if (initialSubtitles != null)
          subtitleProvider.overrideWith(
            (ref) => SubtitleNotifier(initialSubtitles),
          ),
      ],
      child: const MaterialApp(home: StudioScreen()),
    );
  }

  testWidgets('empty Studio locks editing until a video is loaded', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildTestWidget());
    await tester.pump();

    expect(
      find.text('Editor locked · Import a video to begin'),
      findsOneWidget,
    );
    expect(find.text('Style'), findsNothing);
    expect(find.text('Export captions'), findsNothing);
  });

  testWidgets('empty Studio does not expose a caption timeline', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final segments = [
      SubtitleSegment(
        index: 1,
        startTime: Duration.zero,
        endTime: const Duration(seconds: 3),
        text: 'Studio test caption',
        isSelected: false,
      ),
    ];

    await tester.pumpWidget(buildTestWidget(initialSubtitles: segments));
    await tester.pump();

    expect(find.text('Studio test caption'), findsNothing);
    expect(
      find.text(
        'Caption editing is locked until you import or select a video.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('empty Studio does not expose caption export actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildTestWidget());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Export captions'), findsNothing);
    expect(find.text('Import Video'), findsOneWidget);
  });

  testWidgets('StudioScreen renders without overflow on phone dimensions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildTestWidget());
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('No Video Loaded'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Languages'), findsOneWidget);
    expect(find.text('Studio'), findsWidgets);
    expect(find.text('Pro'), findsOneWidget);
  });
}
