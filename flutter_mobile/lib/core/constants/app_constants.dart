class AppConstants {
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://api.captionary.co.zw',
  );
  static const String r2BaseUrl = String.fromEnvironment(
    'R2_BASE_URL',
    defaultValue: 'https://models.captionary.co.zw',
  );
  static const String manifestUrl = String.fromEnvironment(
    'MANIFEST_URL',
    defaultValue: 'https://models.captionary.co.zw/manifest.json',
  );

  /// Canonical upgrade portal URL. Keep in sync with
  /// `react_frontend/src/config/public.ts` (`publicConfig.upgradeWebUrl`).
  static const String upgradeWebUrl = String.fromEnvironment(
    'UPGRADE_WEB_URL',
    defaultValue: 'https://captionary.co.zw/upgrade',
  );

  /// Distribution channel (`direct` | `play`). When `play`, external web
  /// upgrade links are hidden to comply with Google Play billing policies.
  static const String distributionChannel = String.fromEnvironment(
    'DISTRIBUTION_CHANNEL',
    defaultValue: 'direct',
  );

  static bool get isPlayDistribution =>
      distributionChannel.trim().toLowerCase() == 'play';

  /// Canonical donate portal URL. Keep in sync with
  /// `react_frontend/src/config/public.ts` (`publicConfig.donateWebUrl`).
  static const String donateWebUrl = String.fromEnvironment(
    'DONATE_WEB_URL',
    defaultValue: 'https://captionary.co.zw/donate',
  );
  static const String licenseUrl = String.fromEnvironment(
    'LICENSE_URL',
    defaultValue: 'https://captionary.co.zw/terms',
  );
  static const int maxModelSizeBytes = 2 * 1024 * 1024 * 1024; // 2GB
  static const int audioSampleDurationSec = 30;
  static const double storageCapacityGB = 10.0;
  static const Duration donateReminderInterval = Duration(hours: 8);
}
