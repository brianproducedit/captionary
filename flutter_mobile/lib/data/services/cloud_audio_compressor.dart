import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

typedef CloudCompressFFmpegRunner = Future<FFmpegSession> Function(
  String command,
  void Function(FFmpegSession session) completeCallback,
);

/// Compressed audio chunk ready for Cloud AI transcription (`<= 20 MB`).
class CompressedAudioChunk {
  final String filePath;
  final Duration offset;
  final Duration duration;

  const CompressedAudioChunk({
    required this.filePath,
    required this.offset,
    required this.duration,
  });
}

/// Compresses and splits local WAV/audio files into small mono MP3 chunks
/// (`48 kbps`, `16 kHz`, `<= 10 minutes` per chunk) so uploads stay fast
/// and well under Cloudflare Workers AI's ~25 MB payload limit.
class CloudAudioCompressor {
  static const _uuid = Uuid();
  static const Duration defaultChunkDuration = Duration(minutes: 10);

  final Future<Directory> Function()? getTempDirectory;
  final CloudCompressFFmpegRunner? ffmpegRunner;

  const CloudAudioCompressor({this.getTempDirectory, this.ffmpegRunner});

  static String buildCompressCommand({
    required String inputPath,
    required String outputPath,
    Duration? start,
    Duration? duration,
  }) {
    final startArg = start != null && start > Duration.zero
        ? ' -ss ${(start.inMilliseconds / 1000.0).toStringAsFixed(3)}'
        : '';
    final durArg = duration != null && duration > Duration.zero
        ? ' -t ${(duration.inMilliseconds / 1000.0).toStringAsFixed(3)}'
        : '';
    return '-y -threads 1$startArg -i "${_escape(inputPath)}"$durArg '
        '-map 0:a:0 -vn -acodec libmp3lame -b:a 48k -ar 16000 -ac 1 '
        '"${_escape(outputPath)}"';
  }

  static String _escape(String path) => path.replaceAll('"', '\\"');

  /// Estimates WAV duration from file size (16kHz, 16-bit mono = 32,000 bytes/sec).
  static Duration estimateWavDuration(int bytes) {
    final dataBytes = bytes > 44 ? bytes - 44 : bytes;
    if (dataBytes <= 0) return Duration.zero;
    return Duration(milliseconds: ((dataBytes / 32000.0) * 1000).round());
  }

  Future<List<CompressedAudioChunk>> compressAndChunk(
    String audioPath, {
    Duration chunkDuration = defaultChunkDuration,
    void Function(double progress)? onProgress,
  }) async {
    final sourceFile = File(audioPath);
    if (!await sourceFile.exists()) {
      throw FileSystemException('Audio file not found', audioPath);
    }

    final totalBytes = await sourceFile.length();
    final isWav = audioPath.toLowerCase().endsWith('.wav');
    final totalDuration = isWav
        ? estimateWavDuration(totalBytes)
        : Duration.zero;

    final cacheDir = getTempDirectory != null
        ? await getTempDirectory!()
        : await getTemporaryDirectory();
    final outDir = Directory('${cacheDir.path}/cloud_audio');
    if (!await outDir.exists()) {
      await outDir.create(recursive: true);
    }

    final baseName = p.basenameWithoutExtension(audioPath);
    final batchId = _uuid.v4().substring(0, 8);

    // If short or unknown duration and already small, compress in one chunk.
    if (totalDuration == Duration.zero || totalDuration <= chunkDuration) {
      final outPath = '${outDir.path}/${baseName}_${batchId}_0.mp3';
      final ok = await _runFfmpeg(
        buildCompressCommand(inputPath: audioPath, outputPath: outPath),
        outPath,
      );
      if (ok) {
        onProgress?.call(1);
        return [
          CompressedAudioChunk(
            filePath: outPath,
            offset: Duration.zero,
            duration: totalDuration,
          ),
        ];
      }
      // Fallback: if FFmpeg is unavailable (e.g. non-WAV already small), upload original
      if (totalBytes <= 18 * 1024 * 1024) {
        onProgress?.call(1);
        return [
          CompressedAudioChunk(
            filePath: audioPath,
            offset: Duration.zero,
            duration: totalDuration,
          ),
        ];
      }
      throw StateError('Failed to compress audio for Cloud AI upload.');
    }

    final chunks = <CompressedAudioChunk>[];
    var offset = Duration.zero;
    var index = 0;

    try {
      while (offset < totalDuration) {
        final remaining = totalDuration - offset;
        final slice = remaining < chunkDuration ? remaining : chunkDuration;
        final outPath = '${outDir.path}/${baseName}_${batchId}_$index.mp3';
        final ok = await _runFfmpeg(
          buildCompressCommand(
            inputPath: audioPath,
            outputPath: outPath,
            start: offset,
            duration: slice,
          ),
          outPath,
        );
        if (!ok) {
          throw StateError('Failed to compress audio chunk $index.');
        }
        chunks.add(
          CompressedAudioChunk(
            filePath: outPath,
            offset: offset,
            duration: slice,
          ),
        );
        offset += slice;
        index++;
        onProgress?.call(
          (offset.inMilliseconds / totalDuration.inMilliseconds).clamp(
            0.0,
            1.0,
          ),
        );
      }
      return chunks;
    } catch (e) {
      await cleanupChunks(chunks, sourcePath: audioPath);
      rethrow;
    }
  }

  Future<bool> _runFfmpeg(String command, String outputPath) async {
    final completer = Completer<bool>();
    try {
      final runner =
          ffmpegRunner ?? (cmd, cb) => FFmpegKit.executeAsync(cmd, cb);
      await runner(command, (session) async {
        final rc = await session.getReturnCode();
        final exists = await File(outputPath).exists();
        final nonEmpty = exists && (await File(outputPath).length()) > 0;
        completer.complete(ReturnCode.isSuccess(rc) && nonEmpty);
      });
    } catch (e) {
      debugPrint('CloudAudioCompressor error: $e');
      completer.complete(false);
    }
    return completer.future;
  }

  static Future<void> cleanupChunks(
    List<CompressedAudioChunk> chunks, {
    String? sourcePath,
  }) async {
    for (final chunk in chunks) {
      if (sourcePath != null && chunk.filePath == sourcePath) continue;
      try {
        final file = File(chunk.filePath);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {}
    }
  }
}
