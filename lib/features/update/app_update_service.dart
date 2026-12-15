import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// Metadata for a newer desktop release.
class AppUpdate {
  final String version;
  final Uri releasePage;
  final String? releaseNotes;

  const AppUpdate({
    required this.version,
    required this.releasePage,
    this.releaseNotes,
  });
}

/// How often the launch check may ask GitHub, and so how often it may
/// show the update dialog. Releases are weeks apart, and a store install
/// updates itself, so daily would only nag.
const kAppUpdateCheckInterval = Duration(days: 7);

/// True when less than [kAppUpdateCheckInterval] has passed since the last
/// successful check. A missing or future timestamp counts as due.
bool isAppUpdateCheckDue(int? lastCheckMs, DateTime now) {
  if (lastCheckMs == null) return true;
  final last = DateTime.fromMillisecondsSinceEpoch(lastCheckMs);
  final age = now.difference(last);
  return age.isNegative || age >= kAppUpdateCheckInterval;
}

/// True when the user was already shown [candidateVersion] less than
/// [kAppUpdateCheckInterval] ago, so showing it again would only nag.
/// A newer version, or no record, is not snoozed.
bool isAppUpdateSnoozed({
  required String? snoozedVersion,
  required int? snoozedMs,
  required String candidateVersion,
  required DateTime now,
}) {
  if (snoozedVersion == null || snoozedVersion != candidateVersion) {
    return false;
  }
  return !isAppUpdateCheckDue(snoozedMs, now);
}

/// True when this install came from a store, which updates the app by
/// itself. The in-app notice is only for side-loaded (GitHub release)
/// installs, whose users must download a new build themselves.
///
/// Detected at runtime, because a store package reuses the side-loaded
/// binary (the Windows MSIX is built with `--build-windows false`):
/// - Windows: an MSIX from the Microsoft Store runs from `WindowsApps`.
/// - macOS: an App Store build is sandboxed, so the system sets
///   `APP_SANDBOX_CONTAINER_ID`; the DMG build is not sandboxed.
/// - Linux: Flathub (Flatpak) sets `FLATPAK_ID`, Snap sets `SNAP`.
///
/// A build compiled with `--dart-define=STORE_BUILD=true` is also a
/// store build, whatever the runtime markers say.
bool isStoreInstallation({
  required String operatingSystem,
  required String executablePath,
  required Map<String, String> environment,
  bool compiledForStore = false,
}) {
  if (compiledForStore) return true;
  final exe = executablePath.toLowerCase();
  switch (operatingSystem) {
    case 'windows':
      return exe.contains(r'\windowsapps\') || exe.contains('/windowsapps/');
    case 'macos':
      return environment.containsKey('APP_SANDBOX_CONTAINER_ID');
    case 'linux':
      return environment.containsKey('FLATPAK_ID') ||
          environment.containsKey('SNAP');
    default:
      return false;
  }
}

/// Checks GitHub Releases for side-loaded desktop installations.
///
/// This service intentionally does not replace application files itself. The
/// release page provides the signed/packaged installer appropriate for the
/// user's platform, while Store-installed builds continue using Store updates.
class AppUpdateService {
  static const repository = 'dhammanana/epitaka_app';
  static const _apiUri =
      'https://api.github.com/repos/$repository/releases/latest';
  static const releasePage = 'https://github.com/$repository/releases/latest';

  final http.Client _client;
  AppUpdateService({http.Client? client}) : _client = client ?? http.Client();

  static const dismissedVersionKey = 'desktop_update_dismissed_version';
  static const lastCheckKey = 'desktop_update_last_check_ms';
  static const lastShownKey = 'desktop_update_last_shown_ms';
  static const lastShownVersionKey = 'desktop_update_last_shown_version';

  Future<String?> getDismissedVersion() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(dismissedVersionKey);
    } catch (_) {
      return null;
    }
  }

  /// Snooze [version] for [kAppUpdateCheckInterval] after its notice
  /// was shown and deferred ("Later") or acted on ("Download"), without
  /// permanently dismissing it like [dismissVersion] does.
  Future<void> snoozeVersion(String version) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(lastShownVersionKey, version);
      await prefs.setInt(lastShownKey, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}
  }

  Future<void> dismissVersion(String version) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(dismissedVersionKey, version);
    } catch (_) {}
  }

  Future<AppUpdate?> checkForUpdate({String? dismissedVersion}) async {
    if (!_isDesktop) return null;

    // Store installs update themselves; never ask GitHub, never notify.
    if (isStoreInstallation(
      operatingSystem: Platform.operatingSystem,
      executablePath: Platform.resolvedExecutable,
      environment: Platform.environment,
      compiledForStore: const bool.fromEnvironment('STORE_BUILD'),
    )) {
      return null;
    }

    final info = await PackageInfo.fromPlatform();
    final current = Version.parse(info.version);
    if (current == null) return null;

    // Throttle like the DPD check: only a successful answer from GitHub
    // counts, so a failed call is retried next launch, but a successful
    // check (update found or not) silences the notice for a week. That
    // is what keeps a side-loaded install from being asked on every launch.
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    if (!isAppUpdateCheckDue(prefs.getInt(lastCheckKey), now)) return null;

    final response = await _client
        .get(
          Uri.parse(_apiUri),
          headers: const {
            'Accept': 'application/vnd.github+json',
            'X-GitHub-Api-Version': '2022-11-28',
          },
        )
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return null;
    await prefs.setInt(lastCheckKey, now.millisecondsSinceEpoch);

    final json = jsonDecode(response.body);
    if (json is! Map<String, dynamic>) return null;
    final tag = json['tag_name'] as String?;
    final latest = Version.parse(tag ?? '');
    if (latest == null || latest <= current) return null;
    if (dismissedVersion != null && latest.toString() == dismissedVersion) {
      return null;
    }
    if (isAppUpdateSnoozed(
      snoozedVersion: prefs.getString(lastShownVersionKey),
      snoozedMs: prefs.getInt(lastShownKey),
      candidateVersion: latest.toString(),
      now: now,
    )) {
      return null;
    }

    final htmlUrl = json['html_url'] as String?;
    final uri = Uri.tryParse(htmlUrl ?? releasePage);
    if (uri == null || uri.scheme != 'https' || uri.host != 'github.com') {
      return null;
    }

    return AppUpdate(
      version: latest.toString(),
      releasePage: uri,
      releaseNotes: (json['body'] as String?)?.trim(),
    );
  }

  Future<bool> openReleasePage(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  bool get _isDesktop =>
      Platform.isWindows || Platform.isMacOS || Platform.isLinux;
}

/// Small semantic-version value object. GitHub tags may optionally start with
/// `v`; prerelease/build metadata is ignored for update comparison.
class Version implements Comparable<Version> {
  final int major;
  final int minor;
  final int patch;

  const Version(this.major, this.minor, this.patch);

  static Version? parse(String value) {
    final match = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)').firstMatch(value.trim());
    if (match == null) return null;
    return Version(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
  }

  @override
  int compareTo(Version other) {
    final majorResult = major.compareTo(other.major);
    if (majorResult != 0) return majorResult;
    final minorResult = minor.compareTo(other.minor);
    if (minorResult != 0) return minorResult;
    return patch.compareTo(other.patch);
  }

  @override
  String toString() => '$major.$minor.$patch';

  @override
  bool operator ==(Object other) => other is Version && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch);

  bool operator <(Version other) => compareTo(other) < 0;
  bool operator <=(Version other) => compareTo(other) <= 0;
  bool operator >(Version other) => compareTo(other) > 0;
  bool operator >=(Version other) => compareTo(other) >= 0;
}
