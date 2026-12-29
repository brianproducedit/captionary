# Android Versioning and Release Guide

This guide covers how Captionary's Flutter version, Android build number, Git tag,
and automated APK release fit together.

## What changes for the next release?

The current value in [`pubspec.yaml`](../flutter_mobile/pubspec.yaml) is:

```yaml
version: 1.0.2+4
```

Flutter uses the part before `+` as the user-facing version name and the part
after `+` as the build number. On Android these become `versionName` and
`versionCode`, respectively.

The next patch release should be:

| Purpose | Value |
|---|---|
| Flutter version name | `1.0.3` |
| Flutter build number | `5` |
| `pubspec.yaml` value | `1.0.3+5` |
| Git release tag | `v1.0.3` |

Use the patch segment (`2` to `3`) for a small fix or other backward-compatible
change. A backward-compatible feature release would usually increment the
middle segment instead; a breaking release increments the first segment.

The tag does not include the build number. The release workflow checks that the
tag version matches the version name in `pubspec.yaml`; for example, tag
`v1.0.3` must point at a commit whose pubspec version begins with `1.0.3+`.

## Before making a release

1. Make sure the intended release changes are committed and pushed to `main`.
   The tag should refer to a reviewed commit on `main`.
2. Check the current branch and working tree:

   ```powershell
   git branch --show-current
   git status --short
   ```

3. Check that the release tag does not already exist:

   ```powershell
   git tag --list v1.0.3
   ```

   No output means that tag is available.
4. Run the Flutter checks from `flutter_mobile`:

   ```powershell
   Push-Location .\flutter_mobile
   flutter pub get
   flutter analyze
   flutter test
   Pop-Location
   ```

5. If the root [README](../README.md) or
   [Flutter README](../flutter_mobile/README.md) displays the current app
   version, update those displayed version strings to `1.0.3+5` before running
   the release script. The script itself only updates the Flutter `pubspec.yaml`.

## Create the version commit and tag

Run [`create-release-tag.ps1`](../scripts/create-release-tag.ps1) from the
repository root. Do not include the `v` prefix in the version argument:

```powershell
.\scripts\create-release-tag.ps1 -Version 1.0.3
```

Starting from `1.0.2+4`, the script:

1. Changes `flutter_mobile/pubspec.yaml` to `version: 1.0.3+5`.
2. Creates a commit named `chore(release): v1.0.3`.
3. Creates an annotated local Git tag named `v1.0.3`.
4. Prints commands for pushing the commit and tag; it does not push unless
   `-Push` is supplied.

The script has important working-tree behavior: if there are uncommitted
changes, it asks whether to proceed. Answering `y` stages **all** working-tree
changes with `git add -A` and includes them in the release commit. Review
`git status --short` and `git diff` first; do not proceed if unrelated or
unwanted files are present. Prefer committing and pushing other work separately
before starting a release.

After the script completes, verify the local release commit and tag:

```powershell
git --no-pager show --stat --oneline HEAD
git tag --list v1.0.3
git status --short
```

The script assumes the release commit is on `main`. Without `-Push`, push the
commit and tag explicitly after reviewing them:

```powershell
git push origin main
git push origin v1.0.3
```

Alternatively, `.\scripts\create-release-tag.ps1 -Version 1.0.3 -Push` pushes
`main` and the new tag automatically. Only use that option when you have
verified that `main` and the release changes are ready to publish.

## What happens after pushing the tag?

Pushing a tag matching `v*.*.*` starts
[the release workflow](../.github/workflows/release.yml). It builds a
universal APK and ABI-specific APKs, verifies the APK signatures, generates
checksums and release metadata, uploads release files to Cloudflare R2, and
creates or updates the GitHub Release.

The workflow requires the Android signing and R2 repository secrets configured
for this project. A local debug signing key is not a substitute for the
production signing secrets. Follow the run in GitHub Actions and confirm it
finishes successfully before sharing the release.

## Local APK builds

For a quick, locally installable debug APK, run from `flutter_mobile`:

```powershell
flutter build apk --debug
```

Output:

```text
build\app\outputs\flutter-apk\app-debug.apk
```

A production release APK uses `flutter build apk --release` and requires the
local Android production signing setup. The automated tagged release uses the
GitHub Actions signing secrets instead.
