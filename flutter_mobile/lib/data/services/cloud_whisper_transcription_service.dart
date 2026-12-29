import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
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

/// Pro-tier Cloud AI transcription powered by Cloudflare Workers AI
/// (`@cf/openai/whisper-large-v3-turbo`).
///
/// Compresses extracted audio locally, uploads chunk(s) over HTTPS, merges
/// returned timestamps, and deletes temporary compressed audio immediately.
class CloudWhisperTranscriptionService implements TranscriptionService {
  static const String cloudModelQuality = 'cloud';

  final Dio _dio;
  final String _apiBaseUrl;
  final String? Function() readEntitlementToken;
  final CloudAudioCompressor _compressor;
  CancelToken? _activeCancelToken;

  CloudWhisperTranscriptionService({
    Dio? dio,
    String? apiBaseUrl,
    required this.readEntitlementToken,
    CloudAudioCompressor? compressor,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 30),
               sendTimeout: const Duration(minutes: 2),
               receiveTimeout: const Duration(minutes: 3),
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

    final chunks = await _compressor.compressAndChunk(audioPath);
    final cancelToken = CancelToken();
    _activeCancelToken = cancelToken;
    var nextIndex = 1;

    try {
      for (final chunk in chunks) {
        if (cancelToken.isCancelled) break;

        final formData = FormData.fromMap({
          'audio': await MultipartFile.fromFile(
            chunk.filePath,
            filename: p.basename(chunk.filePath),
          ),
          'language': languageCode,
          'task': isTranslate ? 'translate' : 'transcribe',
          if (chunk.duration > Duration.zero)
            'durationSec': chunk.duration.inSeconds.toString(),
        });

        final Response<Map<String, dynamic>> response;
        try {
          response = await _dio.post<Map<String, dynamic>>(
            '$_apiBaseUrl/api/transcribe',
            data: formData,
            cancelToken: cancelToken,
            options: Options(headers: {'Authorization': 'Bearer $token'}),
          );
        } on DioException catch (e) {
          if (CancelToken.isCancel(e)) {
            return;
          }
          final status = e.response?.statusCode;
          final data = e.response?.data;
          final serverError = data is Map<String, dynamic>
              ? (data['error'] as String?)
              : null;
          final serverCode = data is Map<String, dynamic>
              ? (data['code'] as String?)
              : null;
          throw CloudTranscriptionException(
            serverError ??
                'Cloud AI request failed${status != null ? ' (HTTP $status)' : ''}. Check your connection or switch to on-device Whisper.',
            statusCode: status,
            code: serverCode,
          );
        }

        final data = response.data;
        final rawSegments = data?['segments'];
        if (rawSegments is! List) {
          continue;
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
      }
    } finally {
      if (_activeCancelToken == cancelToken) {
        _activeCancelToken = null;
      }
      await CloudAudioCompressor.cleanupChunks(chunks, sourcePath: audioPath);
    }
  }
}
