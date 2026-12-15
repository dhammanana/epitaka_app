import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'core/services/app_analytics.dart';
import 'core/utils/app_initializer.dart';
import 'core/utils/frame_stats.dart';
import 'core/utils/platform_info.dart';
import 'core/utils/startup_timing.dart';
import 'core/utils/system_certs.dart';
import 'features/annotations/services/auth_service.dart';
import 'features/deep_links/deep_link_service.dart';
import 'features/desktop/single_instance.dart';
import 'features/desktop/startup_guard.dart';
import 'features/desktop/startup_log.dart';
import 'features/desktop/window_state.dart';
import 'features/dpd/utils/feedback_urls.dart';
import 'features/reader/providers/reader_tabs_persistence.dart';
import 'features/reader/providers/reader_tabs_provider.dart';

/// Maximum number of identical errors to report in a 2-second window.
/// Prevents the console from being flooded with thousands of repeated
/// framework assertion errors (e.g. !semantics.parentDataDirty) that
/// fire on every frame after the semantics tree enters an inconsistent
/// state.
const int _kMaxRepeatedErrors = 3;

/// Tracks recent errors for deduplication.
final _errorCounts = <int, int>{};
int _lastErrorTimeMs = 0;

/// Global error handler that:
/// 1. Prints the full stack trace for the first few occurrences of an error
/// 2. Suppresses repeated identical errors to prevent console flooding
/// 3. Still logs via [developer.log] for structured access
void _handleFlutterError(FlutterErrorDetails details) {
  AppAnalytics.instance.recordFlutterError(details);
  final now = DateTime.now().millisecondsSinceEpoch;
  final msg = details.exception.toString();
  final hash = msg.hashCode;

  // Reset counter if last occurrence was > 2 seconds ago
  if (now - _lastErrorTimeMs > 2000) {
    _errorCounts.clear();
  }
  _lastErrorTimeMs = now;

  final count = (_errorCounts[hash] ?? 0) + 1;
  _errorCounts[hash] = count;

  if (count <= _kMaxRepeatedErrors) {
    startupLog.error(details.exception, details.stack);
    // Print the full error with stack trace for the first few occurrences
    developer.log(
      '[FLUTTER_ERROR #$count] ${details.exception}\n'
      '${details.stack ?? "(no stack trace)"}',
      name: 'epitaka.framework',
      error: details.exception,
      stackTrace: details.stack,
    );
    FlutterError.dumpErrorToConsole(details);
  } else if (count == _kMaxRepeatedErrors + 1) {
    // Print a summary message once to indicate suppression has started
    developer.log(
      '[FLUTTER_ERROR] Suppressing further identical errors '
      '("${details.exception.toString().substring(0, min(80, details.exception.toString().length))}")',
      name: 'epitaka.framework',
    );
  }
  // After _kMaxRepeatedErrors + 1, silently drop the error to prevent flooding
}

Future<void> main(List<String> args) async {
  // Start the cold-start stopwatch first so every later milestone is
  // reported relative to process start.
  StartupTiming.start();
  StartupTiming.mark('main() entered');

  final launchLink = DeepLinkService.launchLinkOf(args);
  DeepLinkService.launchArgLink = launchLink == null
      ? null
      : Uri.tryParse(launchLink);

  // Capture full stack traces for framework assertion errors.
  // Crashlytics is attached inside [_handleFlutterError] once ready.
  FlutterError.onError = _handleFlutterError;

  WidgetsFlutterBinding.ensureInitialized();

  unawaited(ensureTrustedRoots());

  // Before the window is restored, so a second copy quits with no window and
  // without writing the saved window or tab state.
  if (PlatformInfo.isDesktop && !await _isFirstCopy(launchLink)) exit(0);

  final guard = await _beginStartupGuard();

  if (PlatformInfo.isDesktop) await _restoreDesktopWindow();

  WidgetsBinding.instance.platformDispatcher.onError = (error, stack) {
    startupLog.error(error, stack);
    AppAnalytics.instance.recordError(error, stack, fatal: true);
    return true;
  };

  // Initialise the port the foreground-service task handler uses to
  // communicate with the main isolate (Android downloads). Pure-Dart, cheap
  // and harmless on other platforms; must run before any download can start
  // a foreground service.
  FlutterForegroundTask.initCommunicationPort();
  StartupTiming.mark('foreground-task comm port ready');

  // Run critical initializations before first frame
  await AppInitializer.instance.initCritical();

  final overrides = PlatformInfo.isDesktop
      ? await _restoredTabOverrides()
      : const <Override>[];

  // Paint the first frame immediately. Everything below is non-critical for
  // the first paint and runs in the background: the FTS gate shows a loading
  // spinner until the DB copies + check finish, and cloud/analytics features
  // degrade gracefully until their init completes.
  runApp(ProviderScope(overrides: overrides, child: const EpitakaApp()));
  if (!kReleaseMode) FrameStats.start();
  unawaited(loadFeedbackAppVersion());
  WidgetsBinding.instance.addPostFrameCallback((_) {
    StartupTiming.mark('first frame painted');
    if (guard != null) Timer(const Duration(seconds: 10), guard.finish);
  });

  unawaited(_initBackgroundAsync());

  // Debug-only macOS workaround: with `flutter run -d macos` the window
  // sometimes fails to repaint frames produced after launch (e.g. the
  // "Loading available translations…" screen → setup wizard transition)
  // until the window is activated or resized. Keeping frames scheduled
  // for the first seconds of a debug session makes the UI snap to the
  // latest state. Profile/release builds are unaffected — `kDebugMode` is
  // a const false there, so this whole block is compiled out.
  if (kDebugMode && Platform.isMacOS) {
    _nudgeMacDebugRepaints();
  }
}

/// Windows and Linux keep settings in a JSON file the app can move; macOS
/// and phones do not, so they start as before.
Future<StartupGuard?> _beginStartupGuard() async {
  if (kIsWeb || !(Platform.isWindows || Platform.isLinux)) return null;
  final StartupGuard guard;
  try {
    final dir = await getApplicationSupportDirectory();
    startupLog.open(dir);
    guard = StartupGuard.begin(dir, detectCrashes: !kDebugMode, log: startupLog);
  } catch (e) {
    developer.log('Start-up guard failed, starting as before: $e',
        name: 'epitaka.startup');
    return null;
  }
  pendingStartupRecovery = guard.recovery;
  // Outside the try: a settings file that still cannot be read fails the
  // start as it did before.
  await guard.openSettings();
  return guard;
}

/// A failed check lets the app start: a second window is better than none.
Future<bool> _isFirstCopy(String? launchLink) async {
  try {
    return await claimSingleInstance(
      await getApplicationSupportDirectory(),
      launchLink: launchLink,
      onAnotherLaunch: _bringWindowForward,
      // Kept until the screens exist when this copy is still starting.
      onLink: DeepLinkService.instance.handleUri,
      signInPending: () => AuthService.instance.signInPending,
    );
  } catch (e) {
    developer.log('Single-copy check failed, starting anyway: $e',
        name: 'epitaka.single_instance');
    return true;
  }
}

Future<void> _bringWindowForward() async {
  try {
    await windowManager.ensureInitialized();
    await windowManager.show();
    if (Platform.isLinux) {
      // An X11 window manager ignores a plain focus request from a program the
      // user did not just click on, and a link in a browser starts this call.
      // "Keep above" raises the window at once; it is switched off again after.
      await windowManager.setAlwaysOnTop(true);
      try {
        await windowManager.focus();
        await Future<void>.delayed(const Duration(milliseconds: 300));
      } finally {
        await windowManager.setAlwaysOnTop(false);
      }
    } else {
      await windowManager.focus();
    }
  } catch (e) {
    developer.log('Could not bring the window forward: $e',
        name: 'epitaka.single_instance');
  }
}

/// Reopens the window maximized, full screen or at its last size, then
/// watches it so the next launch can do the same. On Linux the window only
/// appears after the first frame, so a hang here would mean no window at
/// all: the time limit lets the app start with the default window instead.
Future<void> _restoreDesktopWindow() async {
  final prefs = await SharedPreferences.getInstance();
  try {
    await restoreWindowState(prefs).timeout(const Duration(seconds: 2));
  } catch (e) {
    developer.log('Window restore failed, using the default window: $e',
        name: 'epitaka.window');
  }
  windowManager.addListener(WindowStateSaver(prefs));
  StartupTiming.mark('window state restored');
}

/// The tab list starts with the tabs saved at last quit, so the reader opens
/// the active one at its saved place on the first frame. Done here rather
/// than in the provider so tests, which never run [main], never load or save.
Future<List<Override>> _restoredTabOverrides() async {
  final prefs = await SharedPreferences.getInstance();
  final savedTabs = loadSavedReaderTabs(prefs);
  return [
    readerTabsProvider.overrideWith((ref) {
      final notifier = ReaderTabsNotifier(
        savedTabs ?? const ReaderTabsState(tabs: []),
      );
      notifier.addListener(
        (state) => saveReaderTabs(prefs, state),
        fireImmediately: false,
      );
      return notifier;
    }),
  ];
}

/// Background init deferred past the first frame so startup paints fast.
///
/// - Analytics/Firebase may hit network/disk — app works without it.
/// - DB file copies must finish before the FTS check opens the DB, so this
///   warms the shared [ensureDatabasesReady] future early; the FTS gate
///   awaits it and shows loading meanwhile.
/// - Supabase is optional/offline-safe ([AuthService] guards every access),
///   so it can finish whenever.
Future<void> _initBackgroundAsync() async {
  // Get the ProviderScope's ref to initialize Riverpod providers
  // We need to wait for the first frame to have a valid ref
  await Future.delayed(const Duration(milliseconds: 100));
  // The AppInitializer will handle background initialization
  // Note: We can't easily get ref here without ProviderScope being mounted
  // For now, the critical init is done, background init will be triggered from app.dart
  // once the ProviderScope is available.
}

/// Debug-only helper backing the macOS repaint workaround in [main].
///
/// Schedules a few extra frames right after the first frame, then keeps a
/// frame scheduled every ~0.5s while startup settles (async provider
/// transitions such as the manifest fetch can complete several seconds in),
/// stopping after ~15s. Harmless in debug, compiled out elsewhere.
void _nudgeMacDebugRepaints() {
  final binding = WidgetsBinding.instance;
  binding.addPostFrameCallback((_) {
    for (var i = 0; i < 3; i++) {
      binding.scheduleFrame();
    }
    var count = 0;
    Timer.periodic(const Duration(milliseconds: 500), (timer) {
      count++;
      if (count > 30) {
        timer.cancel();
        return;
      }
      binding.scheduleFrame();
    });
  });
}
