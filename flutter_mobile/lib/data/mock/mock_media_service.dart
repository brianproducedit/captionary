import '../services/media_service.dart';
import '../models/media_item.dart';
import 'seed_data.dart';

class MockMediaService implements MediaService {
  @override
  Future<List<MediaItem>> getRecentMedia() async {
    await Future.delayed(const Duration(milliseconds: 400));
    return SeedData.recentMedia;
  }

  @override
  Future<MediaItem?> importVideo({
    void Function(MediaImportProgress progress)? onProgress,
  }) async {
    onProgress?.call(const MediaImportProgress('Preparing sample media...'));
    await Future.delayed(const Duration(seconds: 1));
    onProgress?.call(const MediaImportProgress('Import complete', progress: 1));
    return SeedData.recentMedia.first;
  }

  @override
  Future<void> deleteMedia(String id) async {
    await Future.delayed(const Duration(milliseconds: 300));
  }

  @override
  Future<MediaItem> getMediaById(String id) async {
    await Future.delayed(const Duration(milliseconds: 100));
    return SeedData.recentMedia.firstWhere(
      (m) => m.id == id,
      orElse: () => SeedData.recentMedia.first,
    );
  }

  @override
  Future<void> updateMediaStatus(String id, MediaStatus status) async {}
}
