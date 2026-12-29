import 'dart:convert';

import 'package:captionary/data/services/entitlement_service.dart';
import 'package:captionary/providers/subscription_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Map<String, dynamic> body, int statusCode) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  group('EntitlementService', () {
    test('activateSyncCode parses signed token and tier', () async {
      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      dio.httpClientAdapter = _StubAdapter((options) async {
        expect(options.path, endsWith('/api/entitlements/activate'));
        final body = options.data as Map<String, dynamic>;
        expect(body['syncCode'], 'CAP-ABCD-1234');
        expect(body['deviceId'], 'dev-1');
        return _jsonResponse({
          'ok': true,
          'entitlement': {
            'v': 1,
            'entitlementId': 'ent_1',
            'deviceId': 'dev-1',
            'tier': 'creatorPro',
            'issuedAt': 1700000000000,
            'expiresAt': 1702592000000,
          },
          'token': 'payload.sig',
        }, 200);
      });

      final service = EntitlementService(
        dio: dio,
        apiBaseUrl: 'https://api.captionary.co.zw',
      );
      final result = await service.activateSyncCode(
        syncCode: ' cap-abcd-1234 ',
        deviceId: 'dev-1',
      );

      expect(result.tier, SubscriptionTier.creatorPro);
      expect(result.token, 'payload.sig');
      expect(
        result.expiresAt,
        DateTime.fromMillisecondsSinceEpoch(1702592000000),
      );
    });

    test('activateSyncCode throws EntitlementException on error', () async {
      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      dio.httpClientAdapter = _StubAdapter(
        (_) async =>
            _jsonResponse({'ok': false, 'error': 'Invalid sync code'}, 404),
      );

      final service = EntitlementService(
        dio: dio,
        apiBaseUrl: 'https://api.captionary.co.zw',
      );

      expect(
        () => service.activateSyncCode(syncCode: 'BAD', deviceId: 'dev-1'),
        throwsA(isA<EntitlementException>()),
      );
    });

    test('checkStatus returns null when no active entitlement', () async {
      final dio = Dio(BaseOptions(validateStatus: (_) => true));
      dio.httpClientAdapter = _StubAdapter((options) async {
        expect(options.path, endsWith('/api/entitlements/status'));
        expect(options.queryParameters['deviceId'], 'dev-1');
        return _jsonResponse({
          'ok': true,
          'active': false,
          'tier': 'free',
        }, 200);
      });

      final service = EntitlementService(
        dio: dio,
        apiBaseUrl: 'https://api.captionary.co.zw',
      );
      final result = await service.checkStatus(deviceId: 'dev-1');
      expect(result, isNull);
    });

    test(
      'recoverLicense transfers license and returns newRecoveryKey',
      () async {
        final dio = Dio(BaseOptions(validateStatus: (_) => true));
        dio.httpClientAdapter = _StubAdapter((options) async {
          expect(options.path, endsWith('/api/entitlements/recover'));
          final body = options.data as Map<String, dynamic>;
          expect(body['recoveryKey'], 'CAP-REC-1111-2222-3333-4444');
          expect(body['deviceId'], 'dev-new-2');
          return _jsonResponse({
            'ok': true,
            'entitlement': {
              'v': 1,
              'entitlementId': 'ent_rec_1',
              'deviceId': 'dev-new-2',
              'tier': 'pass30d',
              'issuedAt': 1700000000000,
              'expiresAt': 1702592000000,
            },
            'token': 'new.signed.token',
            'newRecoveryKey': 'CAP-REC-9999-8888-7777-6666',
          }, 200);
        });

        final service = EntitlementService(
          dio: dio,
          apiBaseUrl: 'https://api.captionary.co.zw',
        );
        final result = await service.recoverLicense(
          recoveryKey: 'cap-rec-1111-2222-3333-4444',
          deviceId: 'dev-new-2',
        );

        expect(result.tier, SubscriptionTier.pass30d);
        expect(result.token, 'new.signed.token');
        expect(result.newRecoveryKey, 'CAP-REC-9999-8888-7777-6666');
      },
    );

    test(
      'recoverLicense transfers license and returns newRecoveryKey',
      () async {
        final dio = Dio(BaseOptions(validateStatus: (_) => true));
        dio.httpClientAdapter = _StubAdapter((options) async {
          expect(options.path, endsWith('/api/entitlements/recover'));
          final body = options.data as Map<String, dynamic>;
          expect(body['recoveryKey'], 'CAP-REC-1111-2222-3333-4444');
          expect(body['deviceId'], 'dev-new-2');
          return _jsonResponse({
            'ok': true,
            'entitlement': {
              'v': 1,
              'entitlementId': 'ent_rec_1',
              'deviceId': 'dev-new-2',
              'tier': 'pass30d',
              'issuedAt': 1700000000000,
              'expiresAt': 1702592000000,
            },
            'token': 'new.signed.token',
            'newRecoveryKey': 'CAP-REC-9999-8888-7777-6666',
          }, 200);
        });

        final service = EntitlementService(
          dio: dio,
          apiBaseUrl: 'https://api.captionary.co.zw',
        );
        final result = await service.recoverLicense(
          recoveryKey: 'cap-rec-1111-2222-3333-4444',
          deviceId: 'dev-new-2',
        );

        expect(result.tier, SubscriptionTier.pass30d);
        expect(result.token, 'new.signed.token');
        expect(result.newRecoveryKey, 'CAP-REC-9999-8888-7777-6666');
      },
    );
  });
}
