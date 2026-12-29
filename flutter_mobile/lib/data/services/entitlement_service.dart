import 'package:dio/dio.dart';

import '../../core/constants/app_constants.dart';
import '../../providers/subscription_provider.dart';

class EntitlementActivationResult {
  const EntitlementActivationResult({
    required this.tier,
    required this.token,
    this.expiresAt,
  });

  final SubscriptionTier tier;
  final String token;
  final DateTime? expiresAt;
}

class EntitlementRecoveryResult {
  const EntitlementRecoveryResult({
    required this.tier,
    required this.token,
    required this.newRecoveryKey,
    this.expiresAt,
  });

  final SubscriptionTier tier;
  final String token;
  final String newRecoveryKey;
  final DateTime? expiresAt;
}

class EntitlementException implements Exception {
  const EntitlementException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class EntitlementService {
  EntitlementService({Dio? dio, String? apiBaseUrl})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 20),
              validateStatus: (_) => true,
            ),
          ),
      _apiBaseUrl = (apiBaseUrl ?? AppConstants.apiBaseUrl).replaceAll(
        RegExp(r'/+$'),
        '',
      );

  final Dio _dio;
  final String _apiBaseUrl;

  Future<EntitlementActivationResult> activateSyncCode({
    required String syncCode,
    required String deviceId,
  }) async {
    final normalized = syncCode.trim().toUpperCase();
    if (normalized.isEmpty) {
      throw const EntitlementException(
        'Enter a Sync Code (e.g. CAP-XXXX-XXXX).',
      );
    }

    final response = await _dio.post<dynamic>(
      '$_apiBaseUrl/api/entitlements/activate',
      data: {'syncCode': normalized, 'deviceId': deviceId},
      options: Options(contentType: Headers.jsonContentType),
    );

    final statusCode = response.statusCode ?? 0;
    final body = _asJsonMap(response.data);
    if (statusCode < 200 || statusCode >= 300 || body['ok'] != true) {
      throw EntitlementException(
        (body['error'] as String?) ??
            'Could not activate Sync Code (HTTP $statusCode).',
        statusCode: statusCode,
      );
    }

    return _parseResult(body);
  }

  Future<EntitlementActivationResult?> checkStatus({
    required String deviceId,
  }) async {
    final response = await _dio.get<dynamic>(
      '$_apiBaseUrl/api/entitlements/status',
      queryParameters: {'deviceId': deviceId},
    );

    final statusCode = response.statusCode ?? 0;
    final body = _asJsonMap(response.data);
    if (statusCode < 200 || statusCode >= 300 || body['ok'] != true) {
      throw EntitlementException(
        (body['error'] as String?) ??
            'Could not check entitlement status (HTTP $statusCode).',
        statusCode: statusCode,
      );
    }

    if (body['active'] != true || body['token'] == null) {
      return null;
    }

    return _parseResult(body);
  }

  Future<EntitlementRecoveryResult> recoverLicense({
    required String recoveryKey,
    required String deviceId,
  }) async {
    final normalized = recoveryKey.trim().toUpperCase();
    if (normalized.isEmpty) {
      throw const EntitlementException(
        'Enter your Recovery Key (e.g. CAP-REC-XXXX-XXXX-XXXX-XXXX).',
      );
    }

    final response = await _dio.post<dynamic>(
      '$_apiBaseUrl/api/entitlements/recover',
      data: {'recoveryKey': normalized, 'deviceId': deviceId},
      options: Options(contentType: Headers.jsonContentType),
    );

    final statusCode = response.statusCode ?? 0;
    final body = _asJsonMap(response.data);
    if (statusCode < 200 || statusCode >= 300 || body['ok'] != true) {
      throw EntitlementException(
        (body['error'] as String?) ??
            'Could not recover license (HTTP $statusCode).',
        statusCode: statusCode,
      );
    }

    final base = _parseResult(body);
    final newKey = (body['newRecoveryKey'] as String?) ?? '';
    return EntitlementRecoveryResult(
      tier: base.tier,
      token: base.token,
      newRecoveryKey: newKey,
      expiresAt: base.expiresAt,
    );
  }

  static Map<String, dynamic> _asJsonMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return const {};
  }

  static EntitlementActivationResult _parseResult(Map<String, dynamic> body) {
    final entitlement = _asJsonMap(body['entitlement']);
    final rawTier =
        (entitlement['tier'] as String?) ?? (body['tier'] as String?) ?? '';
    final tier = switch (rawTier) {
      'pass24h' => SubscriptionTier.pass24h,
      'pass30d' => SubscriptionTier.pass30d,
      'pass365d' => SubscriptionTier.pass365d,
      'creatorPro' => SubscriptionTier.creatorPro,
      _ => throw const EntitlementException(
        'Server returned an unrecognized entitlement tier.',
      ),
    };

    final token = body['token'] as String?;
    if (token == null || token.isEmpty) {
      throw const EntitlementException(
        'Server did not return an entitlement token.',
      );
    }

    final expiresAtMs = entitlement['expiresAt'];
    final expiresAt = expiresAtMs is num
        ? DateTime.fromMillisecondsSinceEpoch(expiresAtMs.toInt())
        : null;

    return EntitlementActivationResult(
      tier: tier,
      token: token,
      expiresAt: expiresAt,
    );
  }
}
