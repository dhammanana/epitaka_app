# Contributing to ePitaka

Thanks for helping. This document covers how to report problems, set up the project, and get a change merged.

## Reporting bugs

Open an issue at <https://github.com/dhammanana/epitaka_app/issues> and include:

- Platform, OS version, and app version (Settings → About)
- Which database/language packs were installed
- Steps to reproduce, expected result, actual result
- Logs or a screenshot if you have them

For dictionary corrections, use the feedback link inside the DPD entry rather than a code issue.

## Before you start

- **Open an issue first for anything non-trivial.** Large features or refactors that arrive unannounced are hard to review.
- Keep pull requests focused on one problem. Untangle refactors from fixes.
- Match the surrounding code style; the project uses `flutter_lints` as configured in [`analysis_options.yaml`](analysis_options.yaml).

## Development setup

```bash
flutter pub get
cp .env.example .env                                  # optional: Supabase + Google OAuth
dart run build_runner build --delete-conflicting-outputs
flutter run -d <device>
```

Flutter **3.44.2** is what CI builds with. See the README's *Getting started* section for prerequisites and the first-run data downloads.

## Commit messages

One line, no body, no signature. Subject starts with one of two tags:

```
[Add] Translation Builder export to a user-chosen folder
[Fix] Keep tab scroll position after closing another tab
```

- `[Add]` for new capabilities, `[Fix]` for corrections. No `feat:`, `fix:`, `chore:`, or scopes.
- Sentence case after the tag.
- To name several things, keep it on one line separated by ` - `:
  `[Fix] Desktop UI - drawer nav, library appbar, Vīmaṃsā font control`

## Checks before opening a PR

```bash
flutter analyze
just test-files     # one process per test file; no file can affect another
```

`just test` (combined shards) is the faster routine run, but `just test-files` is the check to run before a PR. If you add a database schema change or a Riverpod provider, regenerate code and commit the generated files:

```bash
dart run build_runner build --delete-conflicting-outputs
```

## Pull request checklist

- [ ] `flutter analyze` is clean
- [ ] Tests pass, and new behavior has a test where practical
- [ ] Generated files (Drift `.g.dart`, Riverpod providers) are committed
- [ ] The change is described in the PR body: what problem it solves and how it was verified
- [ ] User-visible changes are noted for the release "What's New" text

## Working with test data

The Tipiṭaka and dictionary databases are not committed. The setup wizard downloads them, and CI pulls them from `assets/translations_manifest.json` before packaging. On Android, `just android-db` copies local databases onto a connected device.

## Licensing of contributions

By contributing you agree your changes are licensed under the project's [CC BY-NC 4.0](LICENSE) license. Only submit content you have the right to license — see the README's *Acknowledgements* for the upstream sources of text, translations, and dictionary data.

## Questions

Email <epitaka.org@gmail.com> or open a discussion on the issue tracker.
