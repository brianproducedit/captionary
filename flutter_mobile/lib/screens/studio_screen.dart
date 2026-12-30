import 'package:captionary/widgets/app_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../widgets/ad_banner_widget.dart';
import '../widgets/bottom_nav_bar.dart';
import '../widgets/gradient_pill_button.dart';
import '../widgets/ghost_pill_button.dart';
import '../widgets/subtitle_overlay.dart';
import '../widgets/subtitle_correction_sheet.dart';
import '../widgets/stylization_sheet.dart';
import '../providers/caption_style_provider.dart';
import '../providers/subtitle_provider.dart';
import '../providers/export_provider.dart';
import '../providers/editing_provider.dart';
import '../data/models/export_job.dart';
import '../data/models/subtitle_segment.dart';
import '../data/models/caption_style.dart';
import '../providers/player_provider.dart';
import '../providers/engagement_provider.dart';
import '../providers/media_provider.dart';

import '../theme/app_spacing.dart';
import '../widgets/app_toast.dart';
import '../widgets/glass_card.dart';
import '../widgets/caption_timeline.dart';
import '../widgets/caption_export_sheet.dart';
import '../widgets/export_options_sheet.dart';
import '../theme/app_colors_extension.dart';
import '../core/duration_format.dart';
import '../providers/waveform_provider.dart';
import '../providers/caption_pipeline_provider.dart';

import 'dart:async';

import 'package:path/path.dart' as p;

import '../core/performance_logger.dart';
import '../data/services/caption_pipeline.dart';
import '../data/models/cached_transcription.dart';
import '../providers/transcription_cache_provider.dart';
import '../widgets/video_seek_bar.dart';
import '../widgets/skip_indicator_overlay.dart';
import '../widgets/trim_bar.dart';
import '../widgets/crop_overlay.dart';
import '../providers/trim_provider.dart';
import '../core/caption_layout_spec.dart';
import '../core/watermark_renderer.dart';
import '../providers/subscription_provider.dart';
import '../providers/crop_provider.dart';
import '../data/models/playback_quality.dart';
import '../providers/playback_quality_provider.dart';
import '../providers/system_memory_provider.dart';
import '../data/services/storage_service.dart';
import '../data/services/media_service.dart';

class StudioScreen extends ConsumerStatefulWidget {
  final String videoPath;
  const StudioScreen({super.key, this.videoPath = ''});

  @override
  ConsumerState<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends ConsumerState<StudioScreen> {
  bool _isEditMode = true;
  Timer? _autoSaveTimer;
  List<SubtitleSegment>? _lastSavedSegments;
  final GlobalKey<VideoSeekBarState> _seekBarKey =
      GlobalKey<VideoSeekBarState>();
  SkipDirection? _activeSkipDirection;
  int _skipCounter = 0;
  MediaImportProgress? _importProgress;

  @override
  void initState() {
    super.initState();
    if (widget.videoPath.isNotEmpty) {
      PerformanceLogger.recordCheckpoint(
        'import',
        metadata: {'video': p.basename(widget.videoPath)},
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (widget.videoPath.isNotEmpty) {
        final memInfo = await ref
            .read(systemMemoryServiceProvider)
            .getMemoryInfo();
        final quality = ref.read(playbackQualityProvider);
        final maxRes = quality.resolveMaxResolution(memInfo);
        ref
            .read(playerProvider.notifier)
            .initPlayer(widget.videoPath, maxResolution: maxRes);
        _tryAutoRecoverFromCache();
      }
      // Start listening for subtitle edits to auto-save
      _startAutoSaveListener();
    });
  }

  /// If subtitleProvider is empty when studio opens, try loading from cache.
  Future<void> _tryAutoRecoverFromCache() async {
    final currentSegments = ref.read(subtitleProvider);
    if (currentSegments.isNotEmpty) return; // Already have segments

    try {
      final cacheService = ref.read(transcriptionCacheServiceProvider);
      final cached = await cacheService.getCachedTranscription(
        videoPath: widget.videoPath,
      );
      if (cached != null && cached.segments.isNotEmpty && mounted) {
        ref.read(subtitleProvider.notifier).setSegments(cached.segments);
      }
    } catch (_) {
      // Cache recovery is best-effort
    }
  }

  /// Debounced auto-save: whenever subtitles change, save to cache after 3s.
  void _startAutoSaveListener() {
    ref.listenManual<List<SubtitleSegment>>(subtitleProvider, (previous, next) {
      if (next.isEmpty || widget.videoPath.trim().isEmpty) return;
      // Don't save if segments haven't actually changed
      if (_lastSavedSegments != null &&
          _lastSavedSegments!.length == next.length &&
          _lastSavedSegments == next) {
        return;
      }
      _autoSaveTimer?.cancel();
      _autoSaveTimer = Timer(const Duration(seconds: 3), () {
        _saveSegmentsToCache(next);
      });
    });
  }

  Future<void> _saveSegmentsToCache(List<SubtitleSegment> segments) async {
    if (segments.isEmpty || widget.videoPath.trim().isEmpty) return;
    try {
      final cacheService = ref.read(transcriptionCacheServiceProvider);
      final mediaId = p.basenameWithoutExtension(widget.videoPath);
      await cacheService.saveTranscription(
        CachedTranscription(
          videoPath: widget.videoPath,
          mediaId: mediaId,
          segments: segments,
        ),
      );
      _lastSavedSegments = segments;
    } catch (_) {
      // Auto-save failure is non-fatal
    }
  }

  @override
  void deactivate() {
    _autoSaveTimer?.cancel();
    // Flush any pending auto-save immediately
    final currentSegments = ref.read(subtitleProvider);
    if (currentSegments.isNotEmpty && widget.videoPath.trim().isNotEmpty) {
      _saveSegmentsToCache(currentSegments);
    }
    ref.read(playerProvider.notifier).releasePlayer();
    super.deactivate();
  }

  Future<void> _importAndOpenVideo() async {
    if (_importProgress != null) return;
    setState(
      () => _importProgress = const MediaImportProgress(
        'Starting video import...',
      ),
    );
    try {
      final mediaService = ref.read(mediaServiceProvider);
      final item = await mediaService.importVideo(
        onProgress: (progress) {
          if (mounted) setState(() => _importProgress = progress);
        },
      );
      if (item != null && mounted) {
        context.pushReplacement('/studio', extra: item.filePath);
      }
    } catch (e) {
      if (mounted) {
        AppToast.show(
          context,
          message: 'Failed to import video: $e',
          variant: AppToastVariant.error,
        );
      }
    } finally {
      if (mounted) setState(() => _importProgress = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = ref.watch(captionStyleProvider);
    final segments = ref.watch(subtitleProvider);
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    return Scaffold(
      extendBody: true,
      appBar: isLandscape ? null : const AppHeader(subtitle: 'Studio'),
      bottomNavigationBar: isLandscape
          ? null
          : const BottomNavBar(currentIndex: 2),
      body: SafeArea(
        bottom: false,
        child: isLandscape
            ? _buildLandscapeLayout(context, style, segments)
            : _buildPortraitLayout(context, style, segments),
      ),
    );
  }

  Widget _buildLandscapeLayout(
    BuildContext context,
    CaptionStyle style,
    List<SubtitleSegment> segments,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 5,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 8.0, 8.0, 8.0),
            child: Column(
              children: [
                _buildTopToolbar(context),
                const SizedBox(height: 8),
                Expanded(child: _buildVideoCanvas(context, style, segments)),
              ],
            ),
          ),
        ),
        Expanded(
          flex: 4,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8.0, 8.0, 16.0, 16.0),
            children: [
              if (_isEditMode) ...[
                if (widget.videoPath.trim().isEmpty)
                  _buildLockedEditorCard(context)
                else ...[
                  _buildTimelineStudio(context),
                  const SizedBox(height: 12),
                  _buildActionButtons(context),
                ],
              ] else ...[
                _buildPreviewModeCard(context),
              ],
              const SizedBox(height: 16),
              const AdBannerWidget(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPortraitLayout(
    BuildContext context,
    CaptionStyle style,
    List<SubtitleSegment> segments,
  ) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 0),
          child: _buildTopToolbar(context),
        ),
        const SizedBox(height: 12),
        Flexible(
          flex: _isEditMode ? 4 : 7,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: _buildVideoCanvas(context, style, segments),
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          flex: _isEditMode ? 6 : 3,
          child: ListView(
            padding: const EdgeInsets.only(
              left: 16.0,
              right: 16.0,
              bottom: AppSpacing.bottomNavClearance,
            ),
            children: [
              if (_isEditMode) ...[
                if (widget.videoPath.trim().isEmpty)
                  _buildLockedEditorCard(context)
                else ...[
                  _buildTimelineStudio(context),
                  const SizedBox(height: 16),
                  _buildActionButtons(context),
                ],
              ] else ...[
                _buildPreviewModeCard(context),
              ],
              const SizedBox(height: 24),
              const AdBannerWidget(),
            ],
          ),
        ),
      ],
    );
  }

  void _openExportOptions() {
    final nameWithoutExt = widget.videoPath.trim().isNotEmpty
        ? p.basenameWithoutExtension(widget.videoPath)
        : 'video';
    final defaultVideoName = '${nameWithoutExt}_captioned';

    ExportOptionsSheet.show(
      context,
      defaultFileName: defaultVideoName,
      videoDuration: ref.read(playerProvider).duration,
      onConfirmExport:
          ({
            required bool includeWatermark,
            required int targetMaxResolution,
            int? videoBitrateKbps,
            String? customFileName,
          }) async {
            final exportService = ref.read(exportServiceProvider);
            final segments = ref.read(subtitleProvider);
            final style = ref.read(captionStyleProvider);
            final duration = ref.read(playerProvider).duration;

            final timestamp = DateTime.now().millisecondsSinceEpoch;
            final baseName =
                (customFileName != null && customFileName.trim().isNotEmpty)
                ? customFileName.trim()
                : defaultVideoName;
            final storageService = ref.read(storageServiceProvider);
            final outputPath = await storageService.resolveExportVideoPath(
              baseName,
            );

            final stream = exportService.burnCaptions(
              videoPath: widget.videoPath,
              segments: segments,
              style: style,
              outputPath: outputPath,
              videoDuration: duration,
              includeWatermark: includeWatermark,
              targetMaxResolution: targetMaxResolution,
              videoBitrateKbps: videoBitrateKbps,
              trimStart: ref.read(trimProvider).isEnabled
                  ? ref.read(trimProvider).start
                  : null,
              trimEnd: ref.read(trimProvider).isEnabled
                  ? ref.read(trimProvider).end
                  : null,
              cropRect: ref.read(cropProvider).isEnabled
                  ? ref.read(cropProvider).cropRect
                  : null,
            );

            final sourceFileName = p.basename(widget.videoPath);
            final job = ExportJob(
              id: 'export_$timestamp',
              sourceFileName: sourceFileName.isNotEmpty
                  ? sourceFileName
                  : 'Source_Video.mp4',
              outputFileName: outputPath,
              state: ExportState.encoding,
              progress: 0.0,
              resolution: '${targetMaxResolution}p',
              codec: 'h264',
              bitrateMbps: 8,
              estimatedTimeRemaining: const Duration(seconds: 50),
              outputSizeBytes: 0,
              hardwareAcceleration: true,
            );

            ref
                .read(activeExportJobProvider.notifier)
                .startJob(
                  job,
                  stream,
                  onComplete: () {
                    ref.read(engagementProvider.notifier).onExportCompleted();
                  },
                  onCancel: () => exportService.cancel(),
                );
            if (mounted) {
              context.push('/export');
            }
          },
    );
  }

  Widget _buildPreviewModeCard(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Symbols.visibility,
                color: AppColors.tertiary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                'Preview Mode',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.onSurface,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () {
                  setState(() {
                    _isEditMode = true;
                  });
                },
                icon: const Icon(Symbols.edit, size: 16),
                label: const Text('Edit Studio'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Clean viewing mode for subtitle playback. Tap video to Play/Pause, double tap sides to seek +/-10s.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: GhostPillButton(
                  label: 'Export Captions',
                  onTap: () {
                    final defaultName = widget.videoPath.trim().isNotEmpty
                        ? '${p.basenameWithoutExtension(widget.videoPath)}_captions'
                        : 'captions';
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) =>
                          CaptionExportSheet(initialFileName: defaultName),
                    );
                  },
                  isFullWidth: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GradientPillButton(
                  label: 'Burn to Video',
                  icon: Symbols.local_fire_department,
                  onTap: _openExportOptions,
                  isFullWidth: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTopToolbar(BuildContext context) {
    if (widget.videoPath.trim().isEmpty) {
      return GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        borderRadius: 9999,
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Symbols.arrow_back_ios_new, size: 16),
              onPressed: () => context.pop(),
              constraints: const BoxConstraints(),
              padding: EdgeInsets.zero,
            ),
            const SizedBox(width: 10),
            const Icon(
              Symbols.lock,
              size: 18,
              color: AppColors.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Editor locked · Import a video to begin',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }

    final colors =
        Theme.of(context).extension<AppColorsExtension>() ??
        AppColorsExtension.defaultTheme;
    final subtitleNotifier = ref.watch(subtitleProvider.notifier);
    final playerState = ref.watch(playerProvider);
    final playerNotifier = ref.read(playerProvider.notifier);

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
      borderRadius: 9999.0,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Symbols.arrow_back_ios_new, size: 16),
                  color: colors.onSurface,
                  onPressed: () => context.pop(),
                  constraints: const BoxConstraints(),
                  padding: EdgeInsets.zero,
                ),
                const SizedBox(width: 6),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: playerState.isPlaying
                        ? AppColors.tertiary
                        : AppColors.error,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: playerState.isPlaying
                            ? const Color(0x6642A547)
                            : const Color(0x66FFB4AB),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  formatClockHms(playerState.position),
                  style: AppTypography.captionCode.copyWith(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(width: 4),
                // Return to Beginning
                _buildIconButton(
                  Symbols.first_page,
                  tooltip: 'Return to 00:00:00',
                  onTap: () => playerNotifier.seekTo(Duration.zero),
                ),
              ],
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Quality control (RAM optimization)
                _buildQualitySelector(context),
                const SizedBox(width: 4),
                // Speed control
                _buildSpeedSelector(context, playerState, playerNotifier),
                const SizedBox(width: 4),
                _buildIconButton(
                  Symbols.undo,
                  tooltip: 'Undo',
                  onTap: subtitleNotifier.canUndo
                      ? () => subtitleNotifier.undo()
                      : null,
                ),
                const SizedBox(width: 4),
                _buildIconButton(
                  Symbols.redo,
                  tooltip: 'Redo',
                  onTap: subtitleNotifier.canRedo
                      ? () => subtitleNotifier.redo()
                      : null,
                ),
                const SizedBox(width: 4),
                // Demarcation: View Mode vs Edit Mode
                _buildIconButton(
                  _isEditMode ? Symbols.visibility : Symbols.edit,
                  tooltip: _isEditMode
                      ? 'Switch to View Mode'
                      : 'Switch to Edit Studio',
                  onTap: () {
                    setState(() {
                      _isEditMode = !_isEditMode;
                    });
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQualitySelector(BuildContext context) {
    final quality = ref.watch(playbackQualityProvider);
    final memInfo = ref.watch(systemMemoryInfoProvider).asData?.value;
    final resolvedRes = quality.resolveMaxResolution(memInfo);

    return PopupMenuButton<PlaybackQuality>(
      tooltip: 'Playback Preview Quality',
      initialValue: quality,
      onSelected: (selected) {
        ref.read(playbackQualityProvider.notifier).state = selected;
        final res = selected.resolveMaxResolution(memInfo);
        ref.read(playerProvider.notifier).switchPlaybackQuality(res);
      },
      itemBuilder: (context) => [
        for (final q in PlaybackQuality.values)
          PopupMenuItem(
            value: q,
            child: Row(
              children: [
                Icon(
                  q == quality ? Symbols.check : Symbols.videocam,
                  size: 16,
                  color: q == quality
                      ? AppColors.primary
                      : AppColors.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Text(
                  q == PlaybackQuality.auto
                      ? 'Auto (${resolvedRes ?? "Original"}p)'
                      : q.label,
                  style: TextStyle(
                    fontWeight: q == quality
                        ? FontWeight.bold
                        : FontWeight.normal,
                    color: q == quality
                        ? AppColors.primary
                        : AppColors.onSurface,
                  ),
                ),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Symbols.tune,
              size: 12,
              color: AppColors.onSurfaceVariant,
            ),
            const SizedBox(width: 3),
            Text(
              quality == PlaybackQuality.auto ? 'Auto' : quality.shortLabel,
              style: AppTypography.captionCode.copyWith(
                fontWeight: FontWeight.bold,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpeedSelector(
    BuildContext context,
    PlayerState playerState,
    PlayerNotifier playerNotifier,
  ) {
    return PopupMenuButton<double>(
      tooltip: 'Playback Speed',
      initialValue: playerState.playbackSpeed,
      onSelected: (speed) {
        playerNotifier.setPlaybackSpeed(speed);
      },
      itemBuilder: (context) => [
        for (final s in [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
          PopupMenuItem(
            value: s,
            child: Text(
              '${s}x',
              style: TextStyle(
                fontWeight: s == playerState.playbackSpeed
                    ? FontWeight.bold
                    : FontWeight.normal,
                color: s == playerState.playbackSpeed
                    ? AppColors.primary
                    : AppColors.onSurface,
              ),
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '${playerState.playbackSpeed}x',
          style: AppTypography.captionCode.copyWith(
            fontWeight: FontWeight.bold,
            fontSize: 11,
          ),
        ),
      ),
    );
  }

  Widget _buildIconButton(
    IconData icon, {
    String? tooltip,
    VoidCallback? onTap,
  }) {
    return Tooltip(
      message: tooltip ?? '',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: onTap != null
                ? AppColors.surfaceContainerHigh
                : AppColors.surfaceContainerLow,
            shape: BoxShape.circle,
          ),
          child: Icon(
            icon,
            size: 16,
            color: onTap != null
                ? AppColors.onSurface
                : AppColors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyVideoState(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(16.0),
        border: Border.all(
          color: AppColors.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Symbols.lock,
              size: 24,
              color: AppColors.onSurfaceVariant,
            ),
            const SizedBox(height: 6),
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.primaryContainer.withValues(alpha: 0.3),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Symbols.movie_edit,
                size: 22,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'No Video Loaded',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.onSurface,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Select a video from your library or import one to begin editing.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: AppColors.onSurfaceVariant, fontSize: 11),
            ),
            const SizedBox(height: 10),
            if (_importProgress case final progress?) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Flexible(child: Text(progress.message)),
                ],
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: progress.progress),
              const SizedBox(height: 8),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: () => context.go('/library'),
                  icon: const Icon(Symbols.video_library, size: 15),
                  label: const Text(
                    'Media Library',
                    style: TextStyle(fontSize: 12),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.onPrimary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _importAndOpenVideo,
                  icon: const Icon(Symbols.add, size: 15),
                  label: const Text(
                    'Import Video',
                    style: TextStyle(fontSize: 12),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.onSurface,
                    side: const BorderSide(color: AppColors.outlineVariant),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLockedEditorCard(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: const Row(
        children: [
          Icon(Symbols.lock, color: AppColors.onSurfaceVariant),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Caption editing is locked until you import or select a video.',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoCanvas(
    BuildContext context,
    CaptionStyle style,
    List<SubtitleSegment> segments,
  ) {
    if (widget.videoPath.trim().isEmpty) {
      return _buildEmptyVideoState(context);
    }

    final playerState = ref.watch(playerProvider);

    Widget playerWidget;
    if (playerState.error != null) {
      playerWidget = AspectRatio(
        aspectRatio: 16 / 9,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Symbols.error, color: AppColors.error, size: 32),
                const SizedBox(height: 8),
                Text(
                  playerState.error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.onSurface),
                ),
              ],
            ),
          ),
        ),
      );
    } else if (playerState.handle != null && playerState.isInitialized) {
      playerWidget = AspectRatio(
        aspectRatio: playerState.aspectRatio > 0
            ? playerState.aspectRatio
            : 16 / 9,
        child: playerState.buildVideoView(context),
      );
    } else {
      playerWidget = const AspectRatio(
        aspectRatio: 16 / 9,
        child: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    return GestureDetector(
      onTap: () {
        ref.read(playerProvider.notifier).togglePlay();
        _seekBarKey.currentState?.showControls();
      },
      onDoubleTapDown: (details) {
        final screenWidth = MediaQuery.of(context).size.width;
        final isRewind = details.globalPosition.dx < screenWidth / 2;
        ref
            .read(playerProvider.notifier)
            .seekRelative(Duration(seconds: isRewind ? -10 : 10));
        setState(() {
          _activeSkipDirection = isRewind
              ? SkipDirection.rewind
              : SkipDirection.forward;
          _skipCounter++;
        });
        _seekBarKey.currentState?.showControls();
      },
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16.0),
          border: Border.all(color: AppColors.surfaceContainerHigh),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            playerWidget,
            // Scrim
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: 100,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      AppColors.baseCanvas.withValues(alpha: 0.87),
                    ],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                ),
              ),
            ),
            // Live crop region preview on the video frame
            Consumer(
              builder: (context, ref, _) {
                final crop = ref.watch(cropProvider);
                final rect = crop.cropRect;
                if (!crop.isEnabled || rect == null) {
                  return const SizedBox.shrink();
                }
                return Positioned.fill(
                  child: IgnorePointer(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final pxRect = Rect.fromLTWH(
                          rect.left * constraints.maxWidth,
                          rect.top * constraints.maxHeight,
                          rect.width * constraints.maxWidth,
                          rect.height * constraints.maxHeight,
                        );
                        return CustomPaint(
                          painter: _CropPreviewFramePainter(cropRect: pxRect),
                        );
                      },
                    ),
                  ),
                );
              },
            ),
            // Live Free-tier watermark preview matching exported pill badge
            // Scoped to the active crop rect so preview matches post-crop export.
            if (!ref.watch(subscriptionProvider).isPro)
              Positioned.fill(
                child: IgnorePointer(
                  child: Consumer(
                    builder: (context, ref, _) {
                      final crop = ref.watch(cropProvider);
                      final cropRect = crop.isEnabled ? crop.cropRect : null;
                      return LayoutBuilder(
                        builder: (context, constraints) {
                          final activeRect = cropRect != null
                              ? Rect.fromLTWH(
                                  cropRect.left * constraints.maxWidth,
                                  cropRect.top * constraints.maxHeight,
                                  cropRect.width * constraints.maxWidth,
                                  cropRect.height * constraints.maxHeight,
                                )
                              : Rect.fromLTWH(
                                  0,
                                  0,
                                  constraints.maxWidth,
                                  constraints.maxHeight,
                                );
                          final wm = WatermarkLayout.compute(
                            outWidth: activeRect.width.round().clamp(180, 4320),
                            outHeight: activeRect.height.round().clamp(
                              180,
                              4320,
                            ),
                            captionPosition: style.position,
                            captionAlign: style.textAlign,
                          );
                          final align = wm.corner == WatermarkCorner.topRight
                              ? Alignment.topRight
                              : Alignment.topLeft;
                          return Stack(
                            children: [
                              Positioned.fromRect(
                                rect: activeRect,
                                child: Align(
                                  alignment: align,
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      left: wm.marginX.toDouble(),
                                      right: wm.marginX.toDouble(),
                                      top: wm.marginY.toDouble(),
                                    ),
                                    child: Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: wm.padH.toDouble(),
                                        vertical: wm.padV.toDouble(),
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0x99080C14),
                                        borderRadius: BorderRadius.circular(
                                          wm.borderRadius.toDouble(),
                                        ),
                                        border: Border.all(
                                          color: const Color(0x33FFFFFF),
                                          width: 1.0,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Image.asset(
                                            'assets/images/captionary_logo.png',
                                            width: wm.logoSize.toDouble(),
                                            height: wm.logoSize.toDouble(),
                                            filterQuality: FilterQuality.high,
                                            errorBuilder:
                                                (context, error, stack) => Icon(
                                                  Symbols.branding_watermark,
                                                  size: wm.logoSize.toDouble(),
                                                  color: AppColors.allWhite,
                                                ),
                                          ),
                                          SizedBox(width: wm.gap.toDouble()),
                                          Text(
                                            WatermarkRenderer.defaultLabel,
                                            style: TextStyle(
                                              fontFamily:
                                                  CaptionStyle.fontFamily,
                                              fontSize: wm.fontSize.toDouble(),
                                              fontWeight: FontWeight.w700,
                                              color: const Color(0xF0FFFFFF),
                                              height: 1.0,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            // Subtitles preview (scoped to the active crop rect to match export)
            Positioned.fill(
              child: Consumer(
                builder: (context, ref, _) {
                  final crop = ref.watch(cropProvider);
                  final cropRect = crop.isEnabled ? crop.cropRect : null;
                  final activeSegment = ref.watch(activeSubtitleProvider);
                  final isWordAnim = CaptionLayoutSpec.isWordHighlightAnimation(
                    style.animationType,
                  );
                  final activeWordIndex = (activeSegment != null && isWordAnim)
                      ? CaptionLayoutSpec.activeWordIndexForPosition(
                          text: activeSegment.text,
                          startTime: activeSegment.startTime,
                          endTime: activeSegment.endTime,
                          position: playerState.position,
                        )
                      : null;
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final activeRect = cropRect != null
                          ? Rect.fromLTWH(
                              cropRect.left * constraints.maxWidth,
                              cropRect.top * constraints.maxHeight,
                              cropRect.width * constraints.maxWidth,
                              cropRect.height * constraints.maxHeight,
                            )
                          : Rect.fromLTWH(
                              0,
                              0,
                              constraints.maxWidth,
                              constraints.maxHeight,
                            );
                      return Stack(
                        children: [
                          Positioned.fromRect(
                            rect: activeRect,
                            child: SubtitleOverlay(
                              segment: activeSegment,
                              style: style,
                              activeWordIndex: activeWordIndex,
                              onPositionDelta: (deltaPixels) {
                                final canvasHeight = activeRect.height;
                                if (canvasHeight > 0) {
                                  final currentY =
                                      style.position == SubtitlePosition.bottom
                                      ? 0.90
                                      : style.position == SubtitlePosition.top
                                      ? -0.90
                                      : style.position ==
                                            SubtitlePosition.center
                                      ? 0.0
                                      : style.customY;
                                  final deltaNormalized =
                                      (deltaPixels * 2.0) / canvasHeight;
                                  final newY = (currentY + deltaNormalized)
                                      .clamp(-0.90, 0.95);
                                  ref
                                      .read(captionStyleProvider.notifier)
                                      .updateStyle(
                                        style.copyWith(
                                          position: SubtitlePosition.custom,
                                          customY: newY,
                                        ),
                                      );
                                }
                              },
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
            // Play button overlay
            if (!playerState.isPlaying)
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.baseCanvas.withValues(alpha: 0.6),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Symbols.play_arrow,
                  size: 40,
                  color: AppColors.onSurface,
                ),
              ),
            // Skip indicator overlay (double-tap visual feedback)
            if (_activeSkipDirection != null)
              Positioned(
                left: _activeSkipDirection == SkipDirection.rewind ? 24 : null,
                right: _activeSkipDirection == SkipDirection.forward
                    ? 24
                    : null,
                child: SkipIndicatorOverlay(
                  key: ValueKey('skip-overlay-$_skipCounter'),
                  direction: _activeSkipDirection!,
                  onDismissed: () {
                    if (mounted) {
                      setState(() {
                        _activeSkipDirection = null;
                      });
                    }
                  },
                ),
              ),
            // Video seek bar with timestamps
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: VideoSeekBar(key: _seekBarKey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimelineStudio(BuildContext context) {
    final waveform = ref.watch(waveformProvider(widget.videoPath));
    return CaptionTimeline(
      waveform: waveform,
      onOpenCaptionList: () {
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => const SubtitleCorrectionSheet(),
        );
      },
    );
  }

  Widget _buildActionButtons(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => const StylizationSheet(),
                  );
                },
                icon: const Icon(Symbols.palette, size: 18),
                label: const Text('Style'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.onSurface,
                  side: const BorderSide(color: AppColors.surfaceContainerHigh),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: GhostPillButton(
                label: 'Export captions',
                onTap: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => const CaptionExportSheet(),
                  );
                },
                isFullWidth: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: GhostPillButton(
                label: 'Re-align AI',
                onTap: _handleRealignCaptions,
                isFullWidth: true,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Consumer(
                builder: (context, ref, _) {
                  final crop = ref.watch(cropProvider);
                  return OutlinedButton.icon(
                    onPressed: () {
                      ref.read(cropProvider.notifier).toggleEnabled();
                    },
                    icon: Icon(
                      crop.isEnabled ? Symbols.crop_free : Symbols.crop,
                      size: 18,
                    ),
                    label: Text(crop.isEnabled ? 'Crop On' : 'Crop'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: crop.isEnabled
                          ? AppColors.primary
                          : AppColors.onSurface,
                      side: BorderSide(
                        color: crop.isEnabled
                            ? AppColors.primary
                            : AppColors.surfaceContainerHigh,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const TrimBar(),
        Consumer(
          builder: (context, ref, _) {
            final crop = ref.watch(cropProvider);
            if (!crop.isEnabled) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: SizedBox(
                height: 200,
                child: CropOverlay(
                  videoAspectRatio: ref.watch(playerProvider).aspectRatio > 0
                      ? ref.watch(playerProvider).aspectRatio
                      : 16 / 9,
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        GradientPillButton(
          label: 'Burn Captions to Video',
          icon: Symbols.local_fire_department,
          onTap: _openExportOptions,
          isFullWidth: true,
        ),
      ],
    );
  }

  Future<void> _handleRealignCaptions() async {
    if (widget.videoPath.trim().isEmpty) {
      AppToast.show(
        context,
        message: 'No video source loaded to re-align',
        variant: AppToastVariant.warning,
      );
      return;
    }

    final pipelineNotifier = ref.read(captionPipelineProvider.notifier);
    bool isDismissed = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return Consumer(
          builder: (context, ref, child) {
            final pipelineState = ref.watch(captionPipelineProvider);

            return AlertDialog(
              backgroundColor: AppColors.surfaceContainerHigh,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: Row(
                children: [
                  const Icon(Symbols.auto_fix_high, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Re-aligning Captions',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 8),
                  Text(
                    pipelineState.currentAction ?? 'Processing...',
                    style: Theme.of(context).textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  LinearProgressIndicator(
                    value: pipelineState.progress > 0
                        ? pipelineState.progress
                        : null,
                    backgroundColor: AppColors.surfaceContainerHighest,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AppColors.primary,
                    ),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  if (pipelineState.status == CaptionPipelineStatus.error) ...[
                    const SizedBox(height: 12),
                    Text(
                      pipelineState.errorMessage ?? 'An error occurred',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: AppColors.error),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    pipelineNotifier.cancel();
                    if (!isDismissed) {
                      isDismissed = true;
                      Navigator.of(dialogContext).pop();
                    }
                  },
                  child: const Text(
                    'Cancel',
                    style: TextStyle(color: AppColors.onSurfaceVariant),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    try {
      final segments = await pipelineNotifier.run(
        videoPath: widget.videoPath,
        mediaId: 'realign_${DateTime.now().millisecondsSinceEpoch}',
        updateSubtitlesOnSuccess: true,
      );

      if (!isDismissed && mounted) {
        isDismissed = true;
        Navigator.of(context).pop();
      }

      if (mounted) {
        if (segments.isNotEmpty) {
          AppToast.show(
            context,
            message:
                'Captions re-aligned successfully (${segments.length} segments)',
            variant: AppToastVariant.success,
          );
        } else {
          AppToast.show(
            context,
            message: 'Re-align complete (no speech detected)',
            variant: AppToastVariant.info,
          );
        }
      }
    } catch (e) {
      if (!isDismissed && mounted) {
        isDismissed = true;
        Navigator.of(context).pop();
      }
      if (mounted) {
        AppToast.show(
          context,
          message: 'Re-alignment failed: $e',
          variant: AppToastVariant.error,
        );
      }
    }
  }
}

class _CropPreviewFramePainter extends CustomPainter {
  final Rect cropRect;

  const _CropPreviewFramePainter({required this.cropRect});

  @override
  void paint(Canvas canvas, Size size) {
    final dimPaint = Paint()..color = const Color(0x88000000);
    // Dim areas outside the active crop rectangle.
    canvas.drawRect(Rect.fromLTRB(0, 0, size.width, cropRect.top), dimPaint);
    canvas.drawRect(
      Rect.fromLTRB(0, cropRect.bottom, size.width, size.height),
      dimPaint,
    );
    canvas.drawRect(
      Rect.fromLTRB(0, cropRect.top, cropRect.left, cropRect.bottom),
      dimPaint,
    );
    canvas.drawRect(
      Rect.fromLTRB(cropRect.right, cropRect.top, size.width, cropRect.bottom),
      dimPaint,
    );
    final borderPaint = Paint()
      ..color = const Color(0xEEFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawRect(cropRect, borderPaint);
  }

  @override
  bool shouldRepaint(_CropPreviewFramePainter oldDelegate) =>
      oldDelegate.cropRect != cropRect;
}
