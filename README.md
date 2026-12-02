<div align="center">

# ePitaka

**A free, offline Tipiṭaka reader with full dictionary lookup, parallel translations, and AI study tools.**

[![Build](https://github.com/dhammanana/epitaka_app/actions/workflows/build_app.yml/badge.svg)](https://github.com/dhammanana/epitaka_app/actions/workflows/build_app.yml)
[![Flutter](https://img.shields.io/badge/Flutter-3.44.2-02569B?logo=flutter)](https://flutter.dev)
[![License: CC BY-NC 4.0](https://img.shields.io/badge/License-CC%20BY--NC%204.0-lightgrey.svg)](LICENSE)

[Website](https://epitaka.org) · [Download](https://github.com/dhammanana/epitaka_app/releases) · [Report a bug](https://github.com/dhammanana/epitaka_app/issues) · [Contributing](CONTRIBUTING.md)

<img src="docs/epitaka-screenshot.png" alt="ePitaka reader with parallel Pāḷi and translation lines" width="820">

</div>

---

## What is ePitaka?

ePitaka is a reader for the Pāḷi Canon that keeps everything one step away from the text. Pick a book from the library tree, read it as sentence-level parallel lines of Pāḷi and your language, and tap any Pāḷi word to open its full [Digital Pāḷi Dictionary](https://dpdict.net) entry — with grammar, construction, inflection tables, roots, frequency, and sutta examples.

Everything the app needs — the Canon, the dictionary, the translations, the search index, and the passages the AI cites — lives on your device. It runs with no network connection.

## Features

- **Full Chaṭṭha Saṅgāyana Tipiṭaka** in a paragraph-based reading view, with sentence-level Pāḷi and translation side by side
- **Tap-to-look-up DPD** — meanings, grammar, compounds, roots, full inflection tables, families, frequency, sutta examples, and per-word audio
- **25 translation packages** across 24 languages, including Myanmar and Myanmar Nissaya shown simultaneously
- **Full-text (FTS5), fuzzy, and regex search** over Pāḷi and translations
- **Pāḷi in ~18 scripts**, instantly converted — Roman, Sinhala, Devanagari, Thai, Lao, Myanmar, Khmer, Bengali, Gurmukhi, Gujarati, Tai Tham, Telugu, Kannada, Malayalam, Brahmi, Tibetan, Cyrillic, Tamil — with every required font bundled
- **Annotations** — highlights, notes, and bookmarks, with optional cloud sync
- **Text-to-speech** read-aloud with word-sync highlighting
- **Vīmaṃsā** — ask questions about what you are reading; answers are grounded in your local libraries and carry clickable `[book:para:line]` citations into the reader
- **Gavesanā** — describe what you are looking for in plain language and get multi-step AI searches across the Canon
- **Translation Builder** — create a new translation database in your language entirely on-device
- **Built-in MCP server** — expose the Canon as tools to Claude Desktop and other MCP clients
- **Jump to sutta** by code (`MN10`, `AN1.5`, `THI28`), deep links (`epitaka://`), MDX dictionary import, multi-tab reading, and a startup wizard

## Download

| Platform | Distribution |
| --- | --- |
| Windows | [Microsoft Store](https://apps.microsoft.com/detail/9nr3sjfr6cf9) · NSIS installer and MSIX on [Releases](https://github.com/dhammanana/epitaka_app/releases) |
| macOS | DMG on [Releases](https://github.com/dhammanana/epitaka_app/releases) · [Mac App Store build](.github/workflows/apple.yml) |
| Linux | [Flathub](https://flathub.org/apps/org.epitaka.Epitaka) · `.deb`, AppImage, and tarball on [Releases](https://github.com/dhammanana/epitaka_app/releases) |
| Android | [Google Play](https://play.google.com/store/apps/details?id=com.dn.epitaka) · APK/AAB on [Releases](https://github.com/dhammanana/epitaka_app/releases) |
| iOS / iPadOS | Builds are uploaded to TestFlight via GitHub Actions |
| Any browser | Online reader at [epitaka.org](https://epitaka.org) (separate codebase) |

### First run

Installers ship the app, not the data. On first start a setup wizard downloads and verifies (SHA-256, resumable):

| Item | Size | Required |
| --- | --- | --- |
| `epitaka.db` — Pāḷi Tipiṭaka + reading index | ~139 MB zip → ~500 MB installed | Yes |
| English translation (also the AI Q&A corpus) | — | Yes |
| DPD Pāḷi Dictionary (`dpd-mobile.db`) | ~210 MB | Yes |
| Embeddings model for semantic search | ~409 MB | Optional |

Further translation packages, dictionary updates, and "What's New" notes are fetched from the app's own manifest in [assets/translations_manifest.json](assets/translations_manifest.json).

## Tech stack

| Layer | Choice |
| --- | --- |
| Framework | Flutter 3.44.2 / Dart ^3.12.2 |
| State | Riverpod 2 (`flutter_riverpod`, code-generated providers) |
| Navigation | `go_router` |
| Databases | Drift over SQLite (`sqlite3_flutter_libs`), FTS5 full-text search |
| Sync & auth | Supabase, Google Sign-In |
| AI | User-supplied Gemini / OpenAI / Claude / DeepSeek / OpenRouter key, or the built-in provider |
| TTS | `flutter_tts` + `audio_service` |
| Telemetry | Firebase Analytics & Crashlytics (no-op on platforms without config) |

## Getting started

### Prerequisites

- Flutter **3.44.2** (the version CI pins — newer engine builds have caused rendering differences)
- Platform toolchains for whatever you build: Xcode for iOS/macOS, Android SDK + JDK 17, Visual Studio for Windows, GTK 3 + `libasound2-dev` for Linux
- [just](https://github.com/casey/just) (optional, for the task recipes)
- `uv` (optional, only for the combined test runner)

### Setup

```bash
git clone https://github.com/dhammanana/epitaka_app.git
cd epitaka_app
flutter pub get

# Supabase + Google OAuth config (optional — the app degrades gracefully without it)
cp .env.example .env   # then fill in your project values

# Generated code (Drift databases, Riverpod providers)
dart run build_runner build --delete-conflicting-outputs

flutter run -d linux   # or: macos, windows, chrome, <device-id>
```

The Tipiṭaka databases are not in the repo — they are downloaded by the setup wizard on first launch, or by the CI build before it packages an installer. To point the app at an existing database, see `just android-db` in the [justfile](justfile) for the file layout.

### Checks

```bash
flutter analyze                     # flutter_lints, per analysis_options.yaml
just test                           # full suite through combined shards (the routine run)
just test-files                     # one process per file (run once before opening a PR)
```

## Project layout

```
lib/
├── main.dart, app.dart        # entry point, startup guards, app shell
├── core/                      # theme, models, database, providers, services, utils
├── router/                    # go_router configuration
├── shared/                    # reusable widgets
└── features/
    ├── reader/                # tabbed reading view, scroll, TTS reading
    ├── library/, contents/    # book tree and table of contents
    ├── dictionary/, dpd/      # DPD lookup, dictionary panel, DPD downloads
    ├── search/, gavesana/     # FTS/fuzzy/regex search and AI search
    ├── ai_qa/                 # Vīmaṃsā Q&A
    ├── translator/            # on-device Translation Builder
    ├── mcp/                   # local MCP server and tool registry
    ├── annotations/           # highlights, notes, bookmarks (+ sync)
    ├── settings/, desktop/    # preferences, window/startup/platform glue
    └── ...                    # fonts, map, update, onboarding/guide, deep links
assets/                        # fonts, manifest, changelog, icon
test/                          # Flutter tests (mirrors lib/ feature names)
scripts/, tool/                # build, conversion, and maintenance tooling
install/, flathub/             # desktop packaging
docs/                          # architecture notes, features backlog, screenshots
```

## Releases

Builds are produced by GitHub Actions on tag push. Workflows:

- [`build_app.yml`](.github/workflows/build_app.yml) — Android (APK + AAB), Windows (NSIS, ZIP, MSIX), macOS (DMG), Linux (`.deb`, AppImage, tarball), then a GitHub Release
- [`apple.yml`](.github/workflows/apple.yml) — signed iOS and macOS builds uploaded to App Store Connect / TestFlight
- [`flathub-update.yml`](.github/workflows/flathub-update.yml) — Flathub manifest bump

```bash
# 1. Bump the build number in pubspec.yaml (e.g. 1.1.15+47 -> 1.1.15+48).
# 2. Tag and push.
git tag v1.1.15+48
git push origin main --tags
```

The version name comes from `pubspec.yaml` (a `v` tag can override it via [`scripts/app-version.sh`](scripts/app-version.sh)); the build number always comes from `pubspec.yaml`. App Store Connect rejects reused build numbers, so always increment it before tagging.

<details>
<summary>Apple workflow secrets</summary>

Set these as repository secrets (the `apple` environment also works). App ID `6830715108`, team `2VX863B4ZS`, bundle `org.epitaka.app`.

| Secret | Description |
| --- | --- |
| `IOS_CERTIFICATE_BASE64` | base64 `.p12` of "Apple Distribution" |
| `IOS_CERTIFICATE_PASSWORD` | password for the above `.p12` |
| `MACOS_INSTALLER_CERTIFICATE_BASE64` | base64 `.p12` of "Mac Installer Distribution" |
| `MACOS_INSTALLER_CERTIFICATE_PASSWORD` | password for the above `.p12` |
| `IOS_PROVISION_PROFILE_BASE64` | App Store profile for `org.epitaka.app` (iOS) |
| `MACOS_PROVISION_PROFILE_BASE64` | Mac App Store profile for `org.epitaka.app` (macOS) |
| `APPLE_KEY_ID` | App Store Connect API key ID |
| `APPLE_ISSUER_ID` | App Store Connect issuer ID |
| `APPLE_PRIVATE_KEY` | App Store Connect API key `.p8` contents |

After the upload, the "What's New" text and App Review submission are manual steps in App Store Connect.

</details>

## Contributing

Bug reports, translation fixes, and code contributions are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md) for the workflow, commit message format, and test expectations.

Open questions and in-progress work are tracked in [docs/Features.md](docs/Features.md); architecture notes live in [docs/](docs).

## License

Source code is licensed under [CC BY-NC 4.0](LICENSE) — free to use, share, and adapt for non-commercial purposes with attribution. Textual content, translations, and the DPD database retain their own upstream licenses.

## Acknowledgements

- [Digital Pāḷi Dictionary](https://dpdict.net) — dictionary data, grammar, and audio
- [Chaṭṭha Saṅgāyana Tipiṭaka](https://tipitaka.org) — the Pāḷi text
- [SuttaCentral](https://suttacentral.net) and [BJT](https://github.com/orgs/buddhist-nikaya-tipitaka/repositories) — reference numbering and textual parallels
- [Flutter](https://flutter.dev) and the open-source packages listed in [`pubspec.yaml`](pubspec.yaml)
