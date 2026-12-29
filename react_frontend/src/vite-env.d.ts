/// <reference types="vite/client" />

interface ImportMetaEnv {
  readonly VITE_API_BASE_URL?: string;
  readonly VITE_UPGRADE_WEB_URL?: string;
  readonly VITE_DONATE_WEB_URL?: string;
  readonly VITE_LICENSE_URL?: string;
  readonly VITE_R2_PUBLIC_BASE_URL?: string;
  readonly VITE_LATEST_RELEASE_API_URL?: string;
  readonly VITE_DEFAULT_VERSION?: string;
  readonly VITE_GITHUB_REPO?: string;
  readonly VITE_GITHUB_URL?: string;
  readonly VITE_GITHUB_RELEASES_URL?: string;
  readonly VITE_DONATE_KOFI_URL?: string;
  readonly VITE_DONATE_BMAC_URL?: string;
  readonly VITE_DONATE_PAYNOW_URL?: string;
  readonly VITE_DONATE_CRYPTO_ADDRESS?: string;
  readonly VITE_DONATE_CRYPTO_NETWORK?: string;
  readonly VITE_MIN_ANDROID_VERSION?: string;
  readonly VITE_RECOMMENDED_RAM?: string;
}

interface ImportMeta {
  readonly env: ImportMetaEnv;
}

