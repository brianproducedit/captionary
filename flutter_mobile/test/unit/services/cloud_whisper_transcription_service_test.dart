import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:captionary/data/services/cloud_audio_compressor.dart';
import 'package:captionary/data/services/cloud_whisper_transcription_service.dart';

class _FakeSession implements FFmpegSession {
  final ReturnCode _code;
  _FakeSession(this._code);

  @override
  Future<ReturnCode?> getReturnCode() async => _code;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;
  _FakeHttpClientAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await requestStream?.drain<void>();
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late File sampleWav;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('cloud_whisper_test_');
    sampleWav = File('${tempDir.path}/sample.wav')
      ..writeAsBytesSync(List<int>.filled(1024, 1));
  });

  tearDown(() {
    try {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('CloudAudioCompressor builds valid mono 16kHz MP3 command', () {
    final cmd = CloudAudioCompressor.buildCompressCommand(
      inputPath: '/tmp/in.wav',
      outputPath: '/tmp/out.mp3',
      start: const Duration(seconds: 600),
      duration: const Duration(seconds: 300),
    );
    expect(cmd, contains('-ss 600.000'));
    expect(cmd, contains('-t 300.000'));
    expect(cmd, contains('-acodec libmp3lame -b:a 48k -ar 16000 -ac 1'));
  });

  test(
    'throws 401 CloudTranscriptionException when Pro token is missing',
    () async {
      final service = CloudWhisperTranscriptionService(
        readEntitlementToken: () => null,
      );

      await expectLater(
        service.transcribeAudio(
          audioPath: sampleWav.path,
          languageCode: 'en',
          modelPath: 'cloud',
        ),
        throwsA(
          isA<CloudTranscriptionException>().having(
            (e) => e.statusCode,
            'statusCode',
            401,
          ),
        ),
      );
    },
  );

  test('compresses audio, sends Bearer token, merges chunk offsets and cleans up temp files', () async {
    final createdChunks = <String>[];
    // Simulate 25-minute WAV (32,000 bytes/sec * 1500s + 44 header)
    final longWav = File('${tempDir.path}/long.wav')
      ..writeAsBytesSync(List<int>.filled(44 + 32000 * 1500, 0));

    final compressor = CloudAudioCompressor(
      getTempDirectory: () async => tempDir,
      ffmpegRunner: (cmd, onComplete) async {
        final match = RegExp(r'"([^"]+\.mp3)"$').firstMatch(cmd);
        final outPath = match!.group(1)!;
        createdChunks.add(outPath);
        File(outPath)
          ..createSync(recursive: true)
          ..writeAsBytesSync([1, 2, 3, 4]);
        onComplete(_FakeSession(ReturnCode(0)));
        return _FakeSession(ReturnCode(0));
      },
    );

    final authHeaders = <String?>[];
    final progressMessages = <String>[];
    final progressValues = <double>[];
    var callIndex = 0;
    final dio = Dio();
    dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
      authHeaders.add(options.headers['Authorization'] as String?);
      final idx = callIndex++;
      final payload = jsonEncode({
        'ok': true,
        'model': '@cf/openai/whisper-large-v3-turbo',
        'segments': [
          {'startMs': 500, 'endMs': 2500, 'text': 'Chunk $idx line'},
        ],
      });
      return ResponseBody.fromString(
        payload,
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    });

    final service =
        CloudWhisperTranscriptionService(
            dio: dio,
            apiBaseUrl: 'https://api.captionary.co.zw',
            readEntitlementToken: () => 'signed.pro.token',
            compressor: compressor,
          )
          ..onProgress = (progress) {
            progressMessages.add(progress.message);
            progressValues.add(progress.progress);
          };

    final segments = await service.transcribeAudio(
      audioPath: longWav.path,
      languageCode: 'sn',
      modelPath: 'cloud',
    );

    // 25 mins at 10-min chunks -> 3 chunks (0m, 10m, 20m)
    expect(createdChunks.length, 3);
    expect(authHeaders, everyElement('Bearer signed.pro.token'));
    expect(segments.length, 3);
    expect(progressMessages, contains('Cloud AI transcribing chunk 1 of 3...'));
    expect(progressMessages, contains('Completed chunk 3 of 3'));
    expect(progressValues, orderedEquals([...progressValues]..sort()));
    expect(segments[0].startTime, const Duration(milliseconds: 500));
    expect(
      segments[1].startTime,
      const Duration(minutes: 10, milliseconds: 500),
    );

    expect(
      segments[2].startTime,
      const Duration(minutes: 20, milliseconds: 500),
    );

    // Temp compressed chunks must be deleted after completion
    for (final path in createdChunks) {
      expect(File(path).existsSync(), isFalse);
    }
  });

  test(
    'retries one transient server failure and reports chunk progress',
    () async {
      final compressor = CloudAudioCompressor(
        getTempDirectory: () async => tempDir,
        ffmpegRunner: (cmd, onComplete) async {
          final outPath = RegExp(r'"([^"]+\.mp3)"$').firstMatch(cmd)!.group(1)!;
          File(outPath)
            ..createSync(recursive: true)
            ..writeAsBytesSync([1, 2, 3]);
          onComplete(_FakeSession(ReturnCode(0)));
          return _FakeSession(ReturnCode(0));
        },
      );
      var requestCount = 0;
      final dio = Dio()
        ..httpClientAdapter = _FakeHttpClientAdapter((options) async {
          requestCount++;
          if (requestCount == 1) {
            return ResponseBody.fromString(
              '{"error":"temporary"}',
              503,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }
          return ResponseBody.fromString(
            jsonEncode({
              'segments': [
                {'startMs': 0, 'endMs': 1000, 'text': 'Recovered after retry'},
              ],
            }),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });
      final progressMessages = <String>[];
      final service = CloudWhisperTranscriptionService(
        dio: dio,
        readEntitlementToken: () => 'signed.pro.token',
        compressor: compressor,
        retryDelay: Duration.zero,
      )..onProgress = (progress) => progressMessages.add(progress.message);

      final result = await service.transcribeAudio(
        audioPath: sampleWav.path,
        languageCode: 'en',
        modelPath: 'cloud',
      );

      expect(requestCount, 2);
      expect(result.single.text, 'Recovered after retry');
      expect(
        progressMessages,
        contains('Connection interrupted; retrying chunk 1 of 1...'),
      );
    },
  );

  test(
    'surfaces server 429 quota error clearly and cleans up chunks',
    () async {
      String? createdChunk;
      final compressor = CloudAudioCompressor(
        getTempDirectory: () async => tempDir,
        ffmpegRunner: (cmd, onComplete) async {
          final match = RegExp(r'"([^"]+\.mp3)"$').firstMatch(cmd);
          createdChunk = match!.group(1)!;
          File(createdChunk!)
            ..createSync(recursive: true)
            ..writeAsBytesSync([1, 2, 3]);
          onComplete(_FakeSession(ReturnCode(0)));
          return _FakeSession(ReturnCode(0));
        },
      );

      final dio = Dio();
      dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
        return ResponseBody.fromString(
          jsonEncode({
            'ok': false,
            'error': 'Daily Cloud AI fair-use limit reached.',
            'code': 'DAILY_QUOTA_EXCEEDED',
          }),
          429,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final service = CloudWhisperTranscriptionService(
        dio: dio,
        readEntitlementToken: () => 'signed.pro.token',
        compressor: compressor,
      );

      await expectLater(
        service.transcribeAudio(
          audioPath: sampleWav.path,
          languageCode: 'auto',
          modelPath: 'cloud',
        ),
        throwsA(
          isA<CloudTranscriptionException>()
              .having((e) => e.statusCode, 'statusCode', 429)
              .having((e) => e.code, 'code', 'DAILY_QUOTA_EXCEEDED'),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(File(createdChunk!).existsSync(), isFalse);
    },
  );
}
