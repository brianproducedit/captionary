import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../core/constants/app_constants.dart';
import '../models/subtitle_segment.dart';
import 'cloud_audio_compressor.dart';
import 'transcription_service.dart';

class CloudTranscriptionException implements Exception {
  final String message;
  final int? statusCode;
  final String? code;

  const CloudTranscriptionException(this.message, {this.statusCode, this.code});

  @override
  String toString() => message;
}

class CloudTranscriptionProgress {
  final String message;
  final double progress;

  const CloudTranscriptionProgress(this.message, this.progress);
}

/// Pro-tier Cloud AI transcription powered by Cloudflare Workers AI
/// (`@cf/openai/whisper-large-v3-turbo`).
///
/// Compresses extracted audio locally, uploads chunk(s) over HTTPS, merges
/// returned timestamps and deletes temporary compressed audio immediately.
class CloudWhisperTranscriptionService implements TranscriptionService {
  static const String cloudModelQuality = 'cloud';

  final Dio _dio;
  final String _apiBaseUrl;
  final String? Function() readEntitlementToken;
  final CloudAudioCompressor _compressor;
  final Duration retryDelay;
  void Function(CloudTranscriptionProgress progress)? onProgress;
  CancelToken? _activeCancelToken;

  CloudWhisperTranscriptionService({
    Dio? dio,
    String? apiBaseUrl,
    required this.readEntitlementToken,
    CloudAudioCompressor? compressor,
    this.retryDelay = const Duration(seconds: 2),
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 30),
               sendTimeout: const Duration(minutes: 3),
               receiveTimeout: const Duration(minutes: 8),
             ),
           ),
       _apiBaseUrl = (apiBaseUrl ?? AppConstants.apiBaseUrl).replaceAll(
         RegExp(r'/+$'),
         '',
       ),
       _compressor = compressor ?? const CloudAudioCompressor();

  void cancel() {
    _activeCancelToken?.cancel('Cancelled by user');
  }

  @override
  Future<List<SubtitleSegment>> transcribeAudio({
    required String audioPath,
    required String languageCode,
    required String modelPath,
    bool isTranslate = false,
  }) async {
    final segments = <SubtitleSegment>[];
    await for (final seg in transcribeAudioStream(
      audioPath: audioPath,
      languageCode: languageCode,
      modelPath: modelPath,
      isTranslate: isTranslate,
    )) {
      segments.add(seg);
    }
    return segments;
  }

  @override
  Stream<SubtitleSegment> transcribeAudioStream({
    required String audioPath,
    required String languageCode,
    required String modelPath,
    bool isTranslate = false,
  }) async* {
    final token = readEntitlementToken()?.trim();
    if (token == null || token.isEmpty) {
      throw const CloudTranscriptionException(
        'Active Pro pass required for Cloud AI. Activate your Sync Code in Upgrade to Pro.',
        statusCode: 401,
        code: 'UNAUTHORIZED',
      );
    }

    if (!await File(audioPath).exists()) {
      throw FileSystemException('Audio file does not exist', audioPath);
    }

    onProgress?.call(
      const CloudTranscriptionProgress('Preparing compressed audio...', 0),
    );
    final chunks = await _compressor.compressAndChunk(
      audioPath,
      onProgress: (progress) => onProgress?.call(
        CloudTranscriptionProgress(
          'Compressing audio (${(progress * 100).round()}%)...',
          progress * 0.15,
        ),
      ),
    );
    // Drop the full WAV once compressed chunks exist to free memory.
    final sourceIsOnlyChunk =
        chunks.length == 1 && chunks.first.filePath == audioPath;
    if (!sourceIsOnlyChunk) {
      try {
        final source = File(audioPath);
        if (await source.exists() &&
            audioPath.toLowerCase().endsWith('.wav')) {
          await source.delete();
        }
      } catch (_) {}
    }
    final cancelToken = CancelToken();
    _activeCancelToken = cancelToken;
    var nextIndex = 1;

    try {
      for (var chunkIndex = 0; chunkIndex < chunks.length; chunkIndex++) {
        final chunk = chunks[chunkIndex];
        if (cancelToken.isCancelled) break;
        final chunkLabel = 'chunk ${chunkIndex + 1} of ${chunks.length}';
        final progress = 0.15 + (0.8 * chunkIndex / chunks.length);
        onProgress?.call(
          CloudTranscriptionProgress(
            'Cloud AI transcribing $chunkLabel...',
            progress,
          ),
        );

        Response<Map<String, dynamic>> response;
        var attempt = 0;
        while (true) {
          if (cancelToken.isCancelled) return;
          try {
            response = await _dio.post<Map<String, dynamic>>(
              '$_apiBaseUrl/api/transcribe',
              data: FormData.fromMap({
                'audio': await MultipartFile.fromFile(
                  chunk.filePath,
                  filename: p.basename(chunk.filePath),
                ),
                'language': languageCode,
                'task': isTranslate ? 'translate' : 'transcribe',
                if (chunk.duration > Duration.zero)
                  'durationSec': chunk.duration.inSeconds.toString(),
              }),
              cancelToken: cancelToken,
              options: Options(headers: {'Authorization': 'Bearer $token'}),
            );
            break;
          } on DioException catch (e) {
            if (CancelToken.isCancel(e)) return;
            if (attempt == 0 && _isRetryable(e)) {
              attempt++;
              onProgress?.call(
                CloudTranscriptionProgress(
                  'Connection interrupted; retrying $chunkLabel...',
                  progress,
                ),
              );
              await Future<void>.delayed(retryDelay);
              if (cancelToken.isCancelled) return;
              continue;
            }
            final status = e.response?.statusCode;
            final data = e.response?.data;
            final serverError = data is Map<String, dynamic>
                ? (data['error'] as String?)
                : null;
            final serverCode = data is Map<String, dynamic>
                ? (data['code'] as String?)
                : null;
            final detail = serverError ?? _shortHttpDetail(status);
            debugPrint(
              '[CloudWhisper] $chunkLabel failed '
              'url=$_apiBaseUrl/api/transcribe '
              'status=$status type=${e.type} detail=$detail',
            );
            throw CloudTranscriptionException(
              serverError ??
                  'Cloud AI failed on $chunkLabel'
                      '${status != null ? ' (HTTP $status)' : ''}: $detail',
              statusCode: status,
              code: serverCode,
            );
          }
        }

        final data = response.data;
        final rawSegments = data?['segments'];
        if (rawSegments is! List) {
          throw CloudTranscriptionException(
            'Cloud AI returned an invalid response for $chunkLabel.',
            code: 'INVALID_RESPONSE',
          );
        }

        for (final raw in rawSegments) {
          if (raw is! Map) continue;
          final text = (raw['text'] as String?)?.trim() ?? '';
          if (text.isEmpty) continue;
          final startMs = (raw['startMs'] as num?)?.round() ?? 0;
          final endMs = (raw['endMs'] as num?)?.round() ?? (startMs + 500);
          final absStart = chunk.offset + Duration(milliseconds: startMs);
          final absEnd = chunk.offset + Duration(milliseconds: endMs);
          if (absEnd <= absStart) continue;

          yield SubtitleSegment(
            index: nextIndex++,
            startTime: absStart,
            endTime: absEnd,
            text: text,
            isSelected: false,
          );
        }
        onProgress?.call(
          CloudTranscriptionProgress(
            'Completed $chunkLabel',
            0.15 + (0.8 * (chunkIndex + 1) / chunks.length),
          ),
        );
      }
    } finally {
      if (_activeCancelToken == cancelToken) {
        _activeCancelToken = null;
      }
      await CloudAudioCompressor.cleanupChunks(chunks, sourcePath: audioPath);
    }
  }

  String _shortHttpDetail(int? status) {
    switch (status) {
      case 404:
        return 'The transcription address was not found. Redeploy the captionary-api Worker, then retry or use on-device Whisper.';
      case 401:
      case 403:
        return 'This device does not have an active Cloud Pro pass.';
      case 413:
        return 'That audio piece is too large to upload. Try a shorter clip or on-device Whisper.';
      case 429:
        return 'Cloud AI is at its limit for now. Wait and retry, or use on-device Whisper.';
      default:
        return 'Check your connection or use on-device Whisper.';
    }
  }

  bool _isRetryable(DioException error) {
    final status = error.response?.statusCode;
    return error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.connectionError ||
        (status != null && status >= 500);
  }
}
