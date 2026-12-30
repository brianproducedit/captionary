import 'dart:math';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/services/entitlement_service.dart';
import 'engagement_provider.dart';

enum SubscriptionTier { free, pass24h, pass30d, pass365d, creatorPro }

extension SubscriptionTierX on SubscriptionTier {
  String get displayName {
    switch (this) {
      case SubscriptionTier.free:
        return 'Free Beta';
      case SubscriptionTier.pass24h:
        return '24-Hour Pass';
      case SubscriptionTier.pass30d:
        return '30-Day Creator Pass';
      case SubscriptionTier.pass365d:
        return '365-Day Cloud Pro';
      case SubscriptionTier.creatorPro:
        return 'Creator Pro';
    }
  }

  String get priceDisplay {
    switch (this) {
      case SubscriptionTier.free:
        return '\$0';
      case SubscriptionTier.pass24h:
        return '\$0.99';
      case SubscriptionTier.pass30d:
        return '\$3.99';
      case SubscriptionTier.pass365d:
        return '\$19.99';
      case SubscriptionTier.creatorPro:
        return '\$7.99';
    }
  }

  String get billingPeriod {
    switch (this) {
      case SubscriptionTier.free:
        return 'Free Forever';
      case SubscriptionTier.pass24h:
        return '24-Hour Access';
      case SubscriptionTier.pass30d:
        return '30-Day Access • Manual Renewal';
      case SubscriptionTier.pass365d:
        return '365-Day Access • Manual Renewal';
      case SubscriptionTier.creatorPro:
        return 'Legacy Pro Access';
    }
  }

  bool get isTimedPass =>
      this == SubscriptionTier.pass24h ||
      this == SubscriptionTier.pass30d ||
      this == SubscriptionTier.pass365d;
}

class SubscriptionState {
  final SubscriptionTier tier;
  final String deviceId;
  final DateTime? passExpiresAt;
  final String? entitlementToken;

  const SubscriptionState({
    this.tier = SubscriptionTier.free,
    this.deviceId = '',
    this.passExpiresAt,
    this.entitlementToken,
  });

  bool get isPro {
    if (tier == SubscriptionTier.creatorPro) return true;
    if (tier.isTimedPass && passExpiresAt != null) {
      return passExpiresAt!.isAfter(DateTime.now());
    }
    return false;
  }

  bool get isWatermarkMandatory => !isPro;

  int get maxExportResolution => isPro ? 2160 : 720;

  SubscriptionState copyWith({
    SubscriptionTier? tier,
    String? deviceId,
    DateTime? passExpiresAt,
    String? entitlementToken,
    bool clearEntitlementToken = false,
  }) {
    return SubscriptionState(
      tier: tier ?? this.tier,
      deviceId: deviceId ?? this.deviceId,
      passExpiresAt: passExpiresAt ?? this.passExpiresAt,
      entitlementToken: clearEntitlementToken
          ? null
          : (entitlementToken ?? this.entitlementToken),
    );
  }
}

class SubscriptionNotifier extends StateNotifier<SubscriptionState> {
  static const String _prefsKeyDeviceId = 'captionary_anonymous_device_id';
  static const String _prefsKeyTier = 'captionary_subscription_tier';
  static const String _prefsKeyPassExpiry = 'captionary_pass_expiry_ms';
  static const String _prefsKeyEntitlementToken =
      'captionary_entitlement_token';
  static const MethodChannel _deviceIdentityChannel = MethodChannel(
    'com.captionary.captionary/device_identity',
  );

  final SharedPreferences? _prefs;
  final EntitlementService _entitlementService;
  final Future<String?> Function()? stableDeviceIdProvider;

  SubscriptionNotifier([
    this._prefs,
    EntitlementService? entitlementService,
    this.stableDeviceIdProvider,
  ]) : _entitlementService = entitlementService ?? EntitlementService(),
       super(const SubscriptionState()) {
    if (_prefs != null) {
      _loadFromPrefs(_prefs);
    } else {
      _init();
    }
  }

  Future<void> _loadFromPrefs(SharedPreferences prefs) async {
    var id = prefs.getString(_prefsKeyDeviceId);
    if (id == null || id.isEmpty) {
      final platformId = await _readStablePlatformId();
      id = platformId == null || platformId.isEmpty
          ? _generateDeviceId()
          : 'captionary-v1-${sha256.convert(utf8.encode('com.captionary.captionary:$platformId'))}';
      await prefs.setString(_prefsKeyDeviceId, id);
    }

    final tierStr = prefs.getString(_prefsKeyTier);
    final expiryMs = prefs.getInt(_prefsKeyPassExpiry);
    final storedToken = prefs.getString(_prefsKeyEntitlementToken);

    SubscriptionTier initialTier = SubscriptionTier.free;
    DateTime? expiry;

    if (tierStr == SubscriptionTier.creatorPro.name) {
      initialTier = SubscriptionTier.creatorPro;
    } else if (expiryMs != null) {
      final candidate = SubscriptionTier.values
          .where((t) => t.isTimedPass && t.name == tierStr)
          .firstOrNull;
      if (candidate != null) {
        expiry = DateTime.fromMillisecondsSinceEpoch(expiryMs);
        if (expiry.isAfter(DateTime.now())) {
          initialTier = candidate;
        }
      }
    }

    state = SubscriptionState(
      deviceId: id,
      tier: initialTier,
      passExpiresAt: expiry,
      entitlementToken: initialTier == SubscriptionTier.free
          ? null
          : storedToken,
    );
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    await _loadFromPrefs(prefs);
  }

  Future<String?> _readStablePlatformId() async {
    try {
      return await (stableDeviceIdProvider?.call() ??
          _deviceIdentityChannel.invokeMethod<String>('getStableDeviceId'));
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    } catch (e) {
      debugPrint('[Subscription] Stable platform ID unavailable: $e');
      return null;
    }
  }

  static String _generateDeviceId() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
    // Set UUID version 4 and variant
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<void> unlockTier(
    SubscriptionTier tier, {
    Duration? duration,
    DateTime? expiresAt,
    String? entitlementToken,
  }) async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    DateTime? expiry;
    if (tier.isTimedPass) {
      final defaultDuration = switch (tier) {
        SubscriptionTier.pass24h => const Duration(hours: 24),
        SubscriptionTier.pass30d => const Duration(days: 30),
        SubscriptionTier.pass365d => const Duration(days: 365),
        _ => const Duration(hours: 24),
      };
      expiry = expiresAt ?? DateTime.now().add(duration ?? defaultDuration);
      await prefs.setInt(_prefsKeyPassExpiry, expiry.millisecondsSinceEpoch);
    } else {
      await prefs.remove(_prefsKeyPassExpiry);
    }

    if (entitlementToken != null && entitlementToken.isNotEmpty) {
      await prefs.setString(_prefsKeyEntitlementToken, entitlementToken);
    }

    await prefs.setString(_prefsKeyTier, tier.name);
    state = state.copyWith(
      tier: tier,
      passExpiresAt: expiry,
      entitlementToken: entitlementToken,
    );
  }

  Future<void> resetToFree() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await prefs.setString(_prefsKeyTier, SubscriptionTier.free.name);
    await prefs.remove(_prefsKeyPassExpiry);
    await prefs.remove(_prefsKeyEntitlementToken);
    state = state.copyWith(
      tier: SubscriptionTier.free,
      passExpiresAt: null,
      clearEntitlementToken: true,
    );
  }

  Future<EntitlementActivationResult> activateSyncCode(String syncCode) async {
    if (state.deviceId.isEmpty) {
      await _init();
    }
    final result = await _entitlementService.activateSyncCode(
      syncCode: syncCode,
      deviceId: state.deviceId,
    );
    await unlockTier(
      result.tier,
      expiresAt: result.expiresAt,
      entitlementToken: result.token,
    );
    return result;
  }

  Future<bool> restoreFromServer() async {
    if (state.deviceId.isEmpty) {
      await _init();
    }
    final result = await _entitlementService.checkStatus(
      deviceId: state.deviceId,
    );
    if (result == null) {
      return false;
    }
    await unlockTier(
      result.tier,
      expiresAt: result.expiresAt,
      entitlementToken: result.token,
    );
    return true;
  }

  Future<EntitlementRecoveryResult> recoverLicense(String recoveryKey) async {
    if (state.deviceId.isEmpty) {
      await _init();
    }
    final result = await _entitlementService.recoverLicense(
      recoveryKey: recoveryKey,
      deviceId: state.deviceId,
    );
    await unlockTier(
      result.tier,
      expiresAt: result.expiresAt,
      entitlementToken: result.token,
    );
    return result;
  }
}

final entitlementServiceProvider = Provider<EntitlementService>((ref) {
  return EntitlementService();
});

final subscriptionProvider =
    StateNotifierProvider<SubscriptionNotifier, SubscriptionState>((ref) {
      final entitlementService = ref.watch(entitlementServiceProvider);
      try {
        final prefs = ref.watch(sharedPreferencesProvider);
        return SubscriptionNotifier(prefs, entitlementService);
      } catch (_) {
        return SubscriptionNotifier(null, entitlementService);
      }
    });
