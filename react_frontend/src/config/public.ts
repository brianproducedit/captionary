/** Public client configuration loaded from `react_frontend/.env` (`VITE_*`).
 * Never put payment Integration IDs, API keys or R2 upload secrets here.
 */
const env = import.meta.env;
const apiBaseUrl = (env.VITE_API_BASE_URL || 'https://api.captionary.co.zw').replace(
  /\/+$/,
  '',
);

export const publicConfig = {
  apiBaseUrl,
  upgradeWebUrl: env.VITE_UPGRADE_WEB_URL || 'https://captionary.co.zw/upgrade',
  donateWebUrl: env.VITE_DONATE_WEB_URL || 'https://captionary.co.zw/donate',
  /** Set to a public Ko-fi page when one exists. Empty = rail disabled. */
  kofiUrl: env.VITE_DONATE_KOFI_URL || '',
  /** Set to a public Buy Me a Coffee page when one exists. Empty = rail disabled. */
  bmcUrl: env.VITE_DONATE_BMAC_URL || '',
  /** Hosted Paynow checkout URL only — never an Integration ID/Key. Empty = rail disabled. */
  paynowUrl: env.VITE_DONATE_PAYNOW_URL || '',
  /** Public receive address only. Empty = crypto rail disabled. */
  cryptoAddress: env.VITE_DONATE_CRYPTO_ADDRESS || '',
  cryptoNetwork: env.VITE_DONATE_CRYPTO_NETWORK || 'Polygon (USDT/USDC)',
  licenseUrl: env.VITE_LICENSE_URL || 'https://captionary.co.zw/terms',
  githubRepo: env.VITE_GITHUB_REPO || 'brianproducedit/captionary',
  githubUrl: env.VITE_GITHUB_URL || 'https://github.com/brianproducedit/captionary',
  githubReleasesUrl: env.VITE_GITHUB_RELEASES_URL || 'https://captionary.co.zw/download',
  r2PublicBaseUrl:
    env.VITE_R2_PUBLIC_BASE_URL ||
    'https://models.captionary.co.zw/apks',
  latestReleaseApiUrl:
    env.VITE_LATEST_RELEASE_API_URL ||
    'https://models.captionary.co.zw/apks/latest-release.json',
  defaultVersion: env.VITE_DEFAULT_VERSION || '1.0.1',
  minAndroidVersion: env.VITE_MIN_ANDROID_VERSION || 'Android 8.0+ (API 26)',
  recommendedRam: env.VITE_RECOMMENDED_RAM || '4 GB+ RAM',
} as const;
