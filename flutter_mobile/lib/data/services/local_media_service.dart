import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../models/media_item.dart';
import 'media_service.dart';
import 'file_import_service.dart';
import 'ffmpeg_metadata_service.dart';
import 'ffmpeg_thumbnail_service.dart';

class LocalMediaService implements MediaService {
  final FileImportService _importService;
  final FFmpegMetadataService _metadataService;
  final FFmpegThumbnailService _thumbnailService;
  final Future<Directory> Function()? _getAppSupportDir;
  final Future<String?> Function(String videoPath)? _customThumbnailGenerator;

  final List<MediaItem> _cache = [];
  bool _isLoaded = false;

  LocalMediaService({
    FileImportService? importService,
    FFmpegMetadataService? metadataService,
    FFmpegThumbnailService? thumbnailService,
    this._getAppSupportDir,
    this._customThumbnailGenerator,
  }) : _importService = importService ?? FileImportService(),
       _metadataService = metadataService ?? FFmpegMetadataService(),
       _thumbnailService = thumbnailService ?? FFmpegThumbnailService();

  Future<File> _getMetadataFile() async {
    final Directory dir;
    if (_getAppSupportDir != null) {
      dir = await _getAppSupportDir();
    } else {
      dir = await getApplicationSupportDirectory();
    }
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File('${dir.path}/media_items.json');
  }

  Future<void> _ensureLoaded() async {
    if (_isLoaded) return;
    try {
      final file = await _getMetadataFile();
      if (await file.exists()) {
        final content = await file.readAsString();
        if (content.trim().isNotEmpty) {
          final List<dynamic> jsonList = jsonDecode(content) as List<dynamic>;
          _cache.clear();
          for (final raw in jsonList) {
            if (raw is Map<String, dynamic>) {
              final item = MediaItem.fromJson(raw);
              // Verify file existence on disk; if missing, flag as error
              final exists = await File(item.filePath).exists();
              if (!exists) {
                _cache.add(item.copyWith(status: MediaStatus.error));
              } else {
                _cache.add(item);
              }
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[LocalMediaService] Error loading media metadata: $e');
    } finally {
      _isLoaded = true;
    }
  }

  Future<void> _saveToDisk() async {
    try {
      final file = await _getMetadataFile();
      final jsonList = _cache.map((item) => item.toJson()).toList();
      await file.writeAsString(jsonEncode(jsonList), flush: true);
    } catch (e) {
      debugPrint('[LocalMediaService] Error saving media metadata: $e');
    }
  }

  @override
  Future<List<MediaItem>> getRecentMedia() async {
    await _ensureLoaded();
    // Return a defensive copy with refreshed existence check
    final result = <MediaItem>[];
    for (final item in _cache) {
      final exists = await File(item.filePath).exists();
      if (!exists && item.status != MediaStatus.error) {
        result.add(item.copyWith(status: MediaStatus.error));
      } else {
        result.add(item);
      }
    }
    return result;
  }

  @override
  Future<MediaItem?> importVideo({
    void Function(MediaImportProgress progress)? onProgress,
  }) async {
    await _ensureLoaded();

    onProgress?.call(const MediaImportProgress('Choose a video to import...'));
    final originalPath = await _importService.pickVideoFile();
    if (originalPath == null) return null;

    String? cachedPath;
    try {
      onProgress?.call(
        const MediaImportProgress('Copying video...', progress: 0),
      );
      final copiedFile = await _importService.copyToCacheWithProgress(
        originalPath,
        onProgress: (progress) => onProgress?.call(
          MediaImportProgress('Copying video...', progress: progress),
        ),
      );
      cachedPath = copiedFile.path;
      final fileName = originalPath.split(RegExp(r'[\\/]')).last;
      for (var index = 0; index < _cache.length; index++) {
        final existing = _cache[index];
        if (existing.fileName != fileName) continue;
        var existingHash = existing.contentHash;
        if (existingHash == null &&
            existing.fileSizeBytes == copiedFile.sizeBytes &&
            await File(existing.filePath).exists()) {
          try {
            existingHash =
                (await sha256.bind(File(existing.filePath).openRead()).first)
                    .toString();
          } catch (e) {
            debugPrint(
              '[LocalMediaService] Could not fingerprint existing media: $e',
            );
            continue;
          }
        }
        if (existingHash == copiedFile.contentHash) {
          final updated = existing.copyWith(contentHash: existingHash);
          _cache[index] = updated;
          await _importService.deleteCachedFile(cachedPath);
          await _saveToDisk();
          onProgress?.call(
            const MediaImportProgress('Already in your library', progress: 1),
          );
          return updated;
        }
      }

      onProgress?.call(const MediaImportProgress('Analyzing video...'));
      Map<String, dynamic>? metadata;
      try {
        metadata = await _metadataService.extractMetadata(cachedPath);
      } catch (e) {
        debugPrint('[LocalMediaService] Metadata extraction failed: $e');
      }

      final isAudio = MediaItem(
        id: '',
        fileName: originalPath.split(RegExp(r'[\\/]')).last,
        filePath: cachedPath,
        fileSizeBytes: 0,
        resolution: '',
        duration: Duration.zero,
        status: MediaStatus.newItem,
        importedAt: DateTime.now(),
      ).isAudio;

      String? thumbnailPath;
      if (!isAudio) {
        onProgress?.call(
          const MediaImportProgress('Creating video thumbnail...'),
        );
        try {
          if (_customThumbnailGenerator != null) {
            thumbnailPath = await _customThumbnailGenerator(cachedPath);
          } else {
            thumbnailPath = await _thumbnailService.generateThumbnail(
              cachedPath,
            );
          }
        } catch (e) {
          debugPrint('[LocalMediaService] Thumbnail extraction failed: $e');
        }
      }

      final item = MediaItem(
        id: const Uuid().v4(),
        fileName: fileName,
        filePath: cachedPath,
        thumbnailPath: thumbnailPath ?? '',
        duration: metadata?['duration'] ?? Duration.zero,
        resolution: metadata?['resolution'] ?? 'Unknown',
        fileSizeBytes:
            metadata?['sizeBytes'] ?? (await File(cachedPath).length()),
        status: MediaStatus.newItem,
        detectedLanguage: null,
        contentHash: copiedFile.contentHash,
        importedAt: DateTime.now(),
      );

      _cache.insert(0, item);
      await _saveToDisk();
      onProgress?.call(
        const MediaImportProgress('Import complete', progress: 1),
      );
      return item;
    } catch (e) {
      debugPrint('[LocalMediaService] Failed to import video: $e');
      // Failed copy cleanup
      if (cachedPath != null) {
        await _importService.deleteCachedFile(cachedPath);
      }
      rethrow;
    }
  }

  @override
  Future<void> updateMediaStatus(String id, MediaStatus status) async {
    await _ensureLoaded();
    final index = _cache.indexWhere((item) => item.id == id);
    if (index == -1) return;
    _cache[index] = _cache[index].copyWith(status: status);
    await _saveToDisk();
  }

  @override
  Future<void> deleteMedia(String id) async {
    await _ensureLoaded();
    final index = _cache.indexWhere((item) => item.id == id);
    if (index != -1) {
      final item = _cache[index];
      // Clean up cached media file
      await _importService.deleteCachedFile(item.filePath);
      // Clean up thumbnail
      if (item.thumbnailPath != null && item.thumbnailPath!.isNotEmpty) {
        await _thumbnailService.deleteThumbnail(item.thumbnailPath);
      }
      _cache.removeAt(index);
      await _saveToDisk();
    }
  }

  @override
  Future<MediaItem> getMediaById(String id) async {
    await _ensureLoaded();
    return _cache.firstWhere(
      (item) => item.id == id,
      orElse: () => throw Exception('Media item with id $id not found'),
    );
  }
}
