# Captionary Android app

Captionary is an offline-first Flutter app for transcribing, styling and
exporting captions on Android. Free transcription uses Whisper on the device.
Cloud Pro is optional: when selected, the app extracts and compresses audio
locally, sends audio to the Captionary Worker for Cloudflare Workers AI
transcription and burns the returned captions into the video locally. The
original video is not uploaded.

**Source version:** `1.0.3+6` · **Application ID:** `com.captionary.captionary`
· **Minimum Android:** 8.0 (API 26) · **Dart SDK constraint:** `^3.13.1`

## Run and develop

From this directory:

```powershell
flutter pub get

# Fast UI work with in-memory mock services
flutter run --dart-define=BACKEND_MODE=mock

# Real on-device Whisper, FFmpeg and R2 model catalog
flutter run --dart-define=BACKEND_MODE=real

# Tests and static analysis
flutter test
flutter analyze
```

`real` is the default when `BACKEND_MODE` is not set. `local` is an alias for
the same real services; `mock` uses synthetic data and does not run the real
transcription/export pipeline.

Real transcription/export should be exercised on a physical Android device.
Download a supported language model from the in-app Language Packs screen
before running on-device Whisper.

## Product behavior

### Transcription and privacy

- On-device Whisper is the default and works offline after its model is
  installed.
- Cloud AI uses `@cf/openai/whisper-large-v3-turbo` and requires an active Pro
  entitlement. The app uploads compressed audio chunks over HTTPS, not the
  source video. Temporary compressed audio is deleted by the app after use.
- Cloud requests are authenticated with the signed entitlement token. The
  Worker enforces pass daily/monthly limits and an account-wide capacity cap.
- A full live Cloud AI path (checkout, activation, transcription, local export)
  has not been verified on a device against production Payonify keys.

### Export quality and passes

- Free exports are capped at 720p and include the Captionary watermark.
- Pro exports default to watermark-free 1080p. The watermark can be enabled
  manually.
- Pro users can optionally select up to 2160p/4K. This is a maximum dimension
  based on source geometry: lower-resolution footage is not upscaled and crop
  settings can lower the resulting resolution.
- FFmpeg renders the completed video on the device. Cloud Pro does not upload
  or render video files.

Current one-time pass prices are USD; renewal is manual:

| Pass | Price | Cloud AI limits |
|---|---:|---|
| 24-Hour Pass | $0.99 | 90 minutes per pass/day |
| 30-Day Creator Pass | $3.99 | 300 minutes per UTC month; 45 minutes per UTC day |
| 365-Day Cloud Pro | $19.99 | 600 minutes per UTC month; 60 minutes per UTC day |

The Cloudflare Worker is authoritative for quotas and pass expiry. Paid access
is accountless: users activate a pass with a Sync Code and receive a one-time
Recovery Key for moving it to another device.

### AdMob

- Debug builds use Google's official sample test banner unit, which is safe to
  use before the app is published on Google Play.
- Release builds use a configured `ADMOB_BANNER_ID`; the Android manifest
  application ID comes from `ADMOB_APP_ID` in `flutter_mobile/.env` or the
  build environment.
- A failed banner load collapses its space. Check the Flutter console or
  Android Logcat for `[AdService] BannerAd ... failed to load` messages.
- Real ad serving is separate from test ads and depends on AdMob account
  verification, app-store linking and app readiness review.

See [Google's Flutter test ads guide](https://developers.google.com/admob/flutter/test-ads)
before testing with a real AdMob unit. Do not click live ads while developing.

## Release builds

Production releases require `flutter_mobile/android/key.properties` and the
matching production keystore. The Gradle release configuration intentionally
fails if the signing configuration is missing; it does not silently use debug
signing.

Set `ADMOB_APP_ID` through `flutter_mobile/.env` or the process environment.
Pass the production banner unit as a Dart define when building:

```powershell
flutter build apk --release --dart-define=ADMOB_BANNER_ID=YOUR_BANNER_UNIT_ID
```

Replace `YOUR_BANNER_UNIT_ID` with the AdMob banner unit ID. The
`.env.example` contains Google's sample test IDs, not production IDs. For
GitHub Actions releases, configure Android signing, AdMob and R2 values in
repository Actions Secrets; never commit their values.

Build APKs from this directory with `flutter build apk --release`. If invoking
Gradle directly from `android`, use `.\gradlew.bat build --info` for detailed
logs; Gradle does not support a `--verbose` flag.

## Architecture

```text
lib/
  core/          Export geometry, parsers, constants, performance utilities
  data/models/   Media, transcription, entitlement and export models
  data/services/ Whisper, cloud transcription, FFmpeg, R2, ads, storage
  providers/     Riverpod state and service selection
  screens/       Library, studio, languages, export, settings, Pro, donate
  widgets/       Reusable studio, transcription, export and navigation UI
test/
  unit/          Service, model, quota/client and utility tests
  widget/        Screen and widget behavior tests
```

The `BackendMode` provider selects mock or real implementations. Real services
use public R2 URLs for model/catalog downloads and the Cloudflare Worker at
`https://api.captionary.co.zw` for entitlements and optional Cloud AI.

The direct APK distribution opens the hosted Cloud Pro checkout outside the
app. A `DISTRIBUTION_CHANNEL=play` build hides external purchase links; Sync
Code activation and purchase recovery remain in the app.

## Useful focused tests

```powershell
flutter test test/widget/widgets/export_options_sheet_test.dart
flutter test test/widget/widgets/ad_banner_widget_test.dart
flutter test test/unit/services/export_service_watermark_test.dart
```

Repository setup and release notes live in
[docs/DEVELOPMENT_GUIDE.md](../docs/DEVELOPMENT_GUIDE.md) and
[docs/ANDROID_VERSIONING_AND_RELEASE.md](../docs/ANDROID_VERSIONING_AND_RELEASE.md).

## License

Captionary is licensed under the GNU Affero General Public License v3.0
(AGPL-3.0). See [LICENSE](../LICENSE).
