import '../models/media_item.dart';

abstract class MediaService {
  Future<List<MediaItem>> getRecentMedia();
  Future<MediaItem?> importVideo({
    void Function(MediaImportProgress progress)? onProgress,
  });
  Future<void> deleteMedia(String id);
  Future<MediaItem> getMediaById(String id);
  Future<void> updateMediaStatus(String id, MediaStatus status);
}

class MediaImportProgress {
  final String message;
  final double? progress;

  const MediaImportProgress(this.message, {this.progress});
}
