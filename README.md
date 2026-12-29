# Captionary

Captionary is an offline-first Android video captioning studio. It uses on-device
Whisper for free transcription and FFmpeg for local subtitle styling and video
export. Cloud Pro is optional: when selected, compressed audio is sent to the
Captionary Cloudflare Worker for Whisper Large v3 Turbo transcription. The
original video stays on the device.

[![CI](https://github.com/brianproducedit/captionary/actions/workflows/ci.yml/badge.svg)](https://github.com/brianproducedit/captionary/actions/workflows/ci.yml)
[![Release APK](https://github.com/brianproducedit/captionary/actions/workflows/release.yml/badge.svg)](https://github.com/brianproducedit/captionary/actions/workflows/release.yml)
[![Web Portal](https://github.com/brianproducedit/captionary/actions/workflows/react.yml/badge.svg)](https://github.com/brianproducedit/captionary/actions/workflows/react.yml)
[![License: AGPL-3.0](https://img.shields.io/badge/License-AGPL--3.0-blue.svg)](https://www.gnu.org/licenses/agpl-3.0)

## Current project status

- Flutter Android app source version: `1.0.2+4` (`flutter_mobile/pubspec.yaml`).
- Android APKs are distributed through [Captionary Downloads](https://captionary.co.zw/download), Cloudflare R2, and [GitHub Releases](https://github.com/brianproducedit/captionary/releases). The app is not yet published on Google Play.
- The React portal is a static Cloudflare Pages site at [captionary.co.zw](https://captionary.co.zw).
- The Cloudflare Worker API is configured at `api.captionary.co.zw`; public model and APK files use `models.captionary.co.zw`.
- Payonify hosted checkout, accountless Sync Code activation/recovery, and Cloud Pro transcription are implemented. The roadmap still marks the full Payonify-to-device-to-transcription/export acceptance flow and production cutover as pending.
- As of the latest AdMob check on 2026-12-29, AdMob showed account verification and app verification incomplete. Debug builds use Google's sample test banner; live ad serving requires AdMob readiness and a supported public app-store listing.

See [the active roadmaps](docs/roadmaps/README.md) for phase status and
remaining acceptance gates, and the [Android versioning and release guide](docs/ANDROID_VERSIONING_AND_RELEASE.md)
for preparing a tagged APK release.

## Product features

### Transcription and editing

- Free, on-device Whisper transcription works without sending the source video or audio to a server.
- Optional Cloud Pro transcription uses Cloudflare Workers AI (`@cf/openai/whisper-large-v3-turbo`). The app extracts and compresses audio locally, uploads audio chunks over HTTPS, and removes temporary audio files after processing.
- Edit and style subtitles in the studio, then burn them into a local video export.
- Exported videos are rendered on the user's device; video files are not uploaded to Cloudflare.

### Export quality and Pro passes

| Capability | Free | Cloud Pro |
|---|---|---|
| On-device Whisper | Available | Available |
| Cloud AI transcription | Not included | Included with pass-specific quotas |
| Video watermark | Included | Off by default; can be enabled |
| Export resolution | Up to 720p | 1080p by default; optional output up to 4K when the source supports it |

The export resolution is a cap, not an upscaler: selecting 4K does not add detail to
lower-resolution footage, and cropping can reduce the resulting dimensions.
Rendering and watermark removal are local features and do not send video to the
Cloudflare Worker.

Current one-time, manually renewed Cloud Pro offers are denominated in USD:

| Pass | Price | Cloud AI allowance |
|---|---:|---|
| 24-Hour Pass | $0.99 | Up to 90 minutes |
| 30-Day Creator Pass | $3.99 | Up to 300 minutes per UTC month; 45 minutes per UTC day |
| 365-Day Cloud Pro | $19.99 | Up to 600 minutes per UTC month; 60 minutes per UTC day |

The Worker enforces pass quotas and a separate account-wide daily capacity limit.
Quotas and prices may change; the Worker is authoritative. Passes do not renew
automatically. Sync Codes activate a pass in the app, and a one-time Recovery Key
supports accountless device recovery.

### Web portal

The React portal provides:

- `/` — product home
- `/download` — APKs, release information, and checksums
- `/upgrade` — USD Cloud Pro plans and Payonify hosted checkout
- `/payment-confirmation` — order verification and Sync Code display
- `/donate` — optional external contribution rails
- `/about` and `/terms` — project and policy information

Payonify checkout takes place outside the app. Public donation links are configured
separately; rails without a configured public destination remain disabled.

## Architecture

```text
flutter_mobile/      Android app: Flutter, Riverpod, on-device Whisper, FFmpeg
react_frontend/      Static React 19 + TypeScript + Vite portal
cloud_worker/        Cloudflare Worker API: D1, Workers AI, Payonify, entitlements
r2/                  R2 configuration for public APK/model delivery
scripts/              Release and model-upload helpers
docs/roadmaps/        Current implementation plans and acceptance gates
```

The Worker exposes health, checkout, webhook, entitlement, recovery, and
transcription endpoints. Payonify credentials and the entitlement signing key
belong in Cloudflare Worker Secrets, never in the React bundle or APK.

## Development

### Flutter Android app

```powershell
Set-Location flutter_mobile
flutter pub get
flutter run --dart-define=BACKEND_MODE=mock
flutter test
flutter analyze
```

`mock` uses in-memory services for UI work. `local` and `real` use the production
on-device services; `real` is the default and also uses the public R2 model
catalog. See [flutter_mobile/README.md](flutter_mobile/README.md) for device,
export, AdMob, and signing details.

### React portal

```powershell
Set-Location react_frontend
npm ci
npm run dev
npm run lint
npm test
npm run build
```

### Cloudflare Worker

```powershell
Set-Location cloud_worker
npm ci
npm run dev
npm test
npm run typecheck
```

`npm run deploy` deploys the Worker. Use it only when intentionally publishing
backend changes. D1 migrations are managed with `npm run db:migrate:local` and
`npm run db:migrate:remote`.

## Configuration and release

- `flutter_mobile/.env.example` contains public service URLs and Google's sample
  AdMob test IDs. It is a development template, not a source for production
  credentials.
- React `VITE_*` values are public because they are embedded in browser assets.
  Never place payment API keys or Cloudflare credentials in React configuration.
- Configure Payonify and signing secrets in Cloudflare Worker Secrets or GitHub
  Actions Secrets as appropriate. Never commit secret values.
- Debug Flutter builds use Google's sample banner ad unit. Release builds need
  the production AdMob application ID and a `ADMOB_BANNER_ID` Dart define to
  request the configured live unit. Test ads can be used before Play publication;
  live serving is subject to AdMob account verification and app readiness.
- Production APK releases are signed and published by
  [`.github/workflows/release.yml`](.github/workflows/release.yml) from a version
  tag. Follow [scripts/create-release-tag.ps1](scripts/create-release-tag.ps1)
  and preserve the existing signing key for app updates.

## License

Captionary is licensed under the GNU Affero General Public License v3.0
(AGPL-3.0). See [LICENSE](LICENSE).
