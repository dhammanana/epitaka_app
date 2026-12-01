# epitaka_app

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

---

## Release & CI

This project uses GitHub Actions to build and upload iOS and macOS apps to App Store Connect / TestFlight.

### Triggering a build

There are two ways to start a build:

1. **Tag push** — push a git tag starting with `v` to trigger the workflow automatically:
   ```bash
   # 1. Bump the build number in pubspec.yaml first (e.g. 1.1.13+47)
   # 2. Tag and push
   git tag v1.1.13+47
   git push origin main --tags
   ```
   The workflow (`apple.yml`) runs on GitHub's macOS runner, builds iOS + macOS, signs, and uploads to App Store Connect. The build appears in TestFlight after a short processing period.

2. **Manual run** — from the GitHub UI, go to **Actions → Build Apple (iOS & macOS) and upload to App Store Connect** → **Run workflow**. Choose the platform (`both`, `ios`, or `macos`) and whether to upload to App Store Connect or just build and keep the files.

### Build number & version

- The **version name** (`1.1.13`) comes from `pubspec.yaml`'s `version:` field. A tag `v1.1.13` can override it via `scripts/app-version.sh`.
- The **build number** (`+46`, `+47`, etc.) is always read from `pubspec.yaml` via `scripts/app-version.sh`. App Store Connect rejects a build number that has already been used on either platform — so always increment it before tagging (e.g. `1.1.13+47` after `1.1.13+46`).
- The **app ID** is `6830715108` (team `2VX863B4ZS`, bundle `org.epitaka.app`).

### What's manual after the upload

The workflow ends at a validated upload to App Store Connect. After that:

- Add the "What's New" text in App Store Connect / TestFlight.
- Submit the app for App Review (if releasing a new version).

### Secrets (set in repository settings)

The workflow needs these repository secrets (the `apple` environment is also supported):

| Secret | Description |
|---|---|
| `IOS_CERTIFICATE_BASE64` | base64 `.p12` of "Apple Distribution" (2VX863B4ZS) |
| `IOS_CERTIFICATE_PASSWORD` | password for the above .p12 |
| `MACOS_INSTALLER_CERTIFICATE_BASE64` | base64 `.p12` of "Mac Installer Distribution" / "3rd Party Mac Developer Installer" |
| `MACOS_INSTALLER_CERTIFICATE_PASSWORD` | password for the above .p12 |
| `IOS_PROVISION_PROFILE_BASE64` | App Store profile for `org.epitaka.app` (iOS) |
| `MACOS_PROVISION_PROFILE_BASE64` | Mac App Store profile for `org.epitaka.app` (macOS) |
| `APPLE_KEY_ID` | App Store Connect API key ID |
| `APPLE_ISSUER_ID` | App Store Connect issuer ID |
| `APPLE_PRIVATE_KEY` | App Store Connect API key `.p8` content |
