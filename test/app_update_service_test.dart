import 'package:flutter_test/flutter_test.dart';

import 'package:epitaka/features/update/app_update_service.dart';

void main() {
  group('Version', () {
    test('parses release tags with or without v prefix', () {
      expect(Version.parse('v1.2.3'), const Version(1, 2, 3));
      expect(Version.parse('1.2.3'), const Version(1, 2, 3));
      expect(Version.parse('v1.2.3-beta.1'), const Version(1, 2, 3));
    });

    test('rejects malformed versions', () {
      expect(Version.parse('latest'), isNull);
      expect(Version.parse('1.2'), isNull);
      expect(Version.parse(''), isNull);
    });

    test('compares major, minor, and patch components', () {
      expect(Version.parse('1.10.0')! > Version.parse('1.9.9')!, isTrue);
      expect(Version.parse('2.0.0')! > Version.parse('1.99.99')!, isTrue);
      expect(Version.parse('1.2.3')! <= Version.parse('1.2.3')!, isTrue);
    });
  });

  group('isStoreInstallation', () {
    test('detects Microsoft Store (WindowsApps) on Windows', () {
      expect(
        isStoreInstallation(
          operatingSystem: 'windows',
          executablePath:
              r'C:\Program Files\WindowsApps\Dhammanana.ePitaka_1.2.3\epitaka.exe',
          environment: const {},
        ),
        isTrue,
      );
    });

    test('side-loaded Windows install is not a store install', () {
      expect(
        isStoreInstallation(
          operatingSystem: 'windows',
          executablePath: r'C:\Program Files\ePitaka\epitaka.exe',
          environment: const {},
        ),
        isFalse,
      );
    });

    test('detects sandboxed macOS (App Store) build', () {
      expect(
        isStoreInstallation(
          operatingSystem: 'macos',
          executablePath: '/Applications/ePitaka.app/Contents/MacOS/epitaka',
          environment: const {'APP_SANDBOX_CONTAINER_ID': 'com.example'},
        ),
        isTrue,
      );
      expect(
        isStoreInstallation(
          operatingSystem: 'macos',
          executablePath: '/Applications/ePitaka.app/Contents/MacOS/epitaka',
          environment: const {},
        ),
        isFalse,
      );
    });

    test('detects Flatpak/Snap on Linux, not a plain install', () {
      expect(
        isStoreInstallation(
          operatingSystem: 'linux',
          executablePath: '/usr/bin/epitaka',
          environment: const {'FLATPAK_ID': 'app.example'},
        ),
        isTrue,
      );
      expect(
        isStoreInstallation(
          operatingSystem: 'linux',
          executablePath: '/usr/bin/epitaka',
          environment: const {'SNAP': 'epitaka'},
        ),
        isTrue,
      );
      expect(
        isStoreInstallation(
          operatingSystem: 'linux',
          executablePath: '/usr/bin/epitaka',
          environment: const {},
        ),
        isFalse,
      );
    });

    test('compiledForStore always wins', () {
      expect(
        isStoreInstallation(
          operatingSystem: 'windows',
          executablePath: r'C:\ePitaka\epitaka.exe',
          environment: const {},
          compiledForStore: true,
        ),
        isTrue,
      );
    });
  });

  group('isAppUpdateCheckDue', () {
    final now = DateTime(2026, 12, 15, 12);

    test('due with no previous check', () {
      expect(isAppUpdateCheckDue(null, now), isTrue);
    });

    test('not due within 7 days, due after', () {
      final sixDays = now.subtract(const Duration(days: 6));
      final sevenDays = now.subtract(kAppUpdateCheckInterval);
      expect(
        isAppUpdateCheckDue(sixDays.millisecondsSinceEpoch, now),
        isFalse,
      );
      expect(
        isAppUpdateCheckDue(sevenDays.millisecondsSinceEpoch, now),
        isTrue,
      );
    });

    test('future timestamp counts as due', () {
      final future = now.add(const Duration(days: 1));
      expect(isAppUpdateCheckDue(future.millisecondsSinceEpoch, now), isTrue);
    });
  });

  group('isAppUpdateSnoozed', () {
    final now = DateTime(2026, 12, 15, 12);
    final recent = now.subtract(const Duration(days: 3));

    test('snoozed same version within interval', () {
      expect(
        isAppUpdateSnoozed(
          snoozedVersion: '1.2.3',
          snoozedMs: recent.millisecondsSinceEpoch,
          candidateVersion: '1.2.3',
          now: now,
        ),
        isTrue,
      );
    });

    test('newer version is not snoozed', () {
      expect(
        isAppUpdateSnoozed(
          snoozedVersion: '1.2.3',
          snoozedMs: recent.millisecondsSinceEpoch,
          candidateVersion: '1.3.0',
          now: now,
        ),
        isFalse,
      );
    });

    test('same version after interval is not snoozed', () {
      final old = now.subtract(const Duration(days: 8));
      expect(
        isAppUpdateSnoozed(
          snoozedVersion: '1.2.3',
          snoozedMs: old.millisecondsSinceEpoch,
          candidateVersion: '1.2.3',
          now: now,
        ),
        isFalse,
      );
    });

    test('no record is not snoozed', () {
      expect(
        isAppUpdateSnoozed(
          snoozedVersion: null,
          snoozedMs: null,
          candidateVersion: '1.2.3',
          now: now,
        ),
        isFalse,
      );
    });
  });
}
