/// The desktop settings window reopens on the page the user last chose.
library;

import 'dart:async';

import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/features/settings/screens/help_screen.dart';
import 'package:epitaka/features/settings/widgets/desktop_settings_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<SettingsCategory> pages() => [
  for (final n in ['One', 'Two', 'Three'])
    SettingsCategory(
      id: n.toLowerCase(),
      icon: Icons.tune,
      title: n,
      body: Text('body $n'),
    ),
];

Widget window({String? initialId}) => MaterialApp(
  locale: const Locale('en'),
  supportedLocales: AppLocalizationsDelegate.supportedLocales,
  localizationsDelegates: const [AppLocalizationsDelegate()],
  home: Scaffold(
    body: DesktopSettingsDialog(
      categories: pages(),
      sidebarWidth: 230,
      initialId: initialId,
    ),
  ),
);

/// The first frame is empty until the localisations load.
Future<void> show(WidgetTester tester, Widget w) async {
  await tester.pumpWidget(w);
  await tester.pump(const Duration(milliseconds: 100));
}

/// A desktop-sized window for the tests that open the real settings window.
void desktop(WidgetTester tester) {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// A full app whose home hands its context to [opener], so a test can call
/// the opener the way the app's own buttons do.
Widget appHost(void Function(BuildContext) opener) => ProviderScope(
  child: MaterialApp(
    locale: const Locale('en'),
    supportedLocales: AppLocalizationsDelegate.supportedLocales,
    localizationsDelegates: const [
      AppLocalizationsDelegate(),
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ],
    home: Builder(
      builder: (c) {
        opener(c);
        return const Scaffold(body: Text('host'));
      },
    ),
  ),
);

/// Gives real time to the opener's work until [finder] is on screen.
Future<void> until(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 50 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsOneWidget);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('with nothing saved it opens on the first page', (tester) async {
    await show(tester, window());
    expect(find.text('body One'), findsOneWidget);
  });

  testWidgets('choosing a page saves it, and the next window opens there', (
    tester,
  ) async {
    await show(tester, window());
    await tester.tap(find.text('Three'));
    await tester.pump();
    expect(find.text('body Three'), findsOneWidget);

    final saved = await tester.runAsync(loadLastSettingsCategory);
    expect(saved, 'three');

    // Close the window, so the next one is built from scratch.
    await tester.pumpWidget(const SizedBox());
    await show(tester, window(initialId: saved));
    expect(find.text('body Three'), findsOneWidget);
  });

  // The tests above build the window by hand; this one opens it the way the
  // app does, so it fails if the saved page is not handed to the window.
  testWidgets('the settings window the app opens shows the saved page', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'settings_last_category': 'help'});
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizationsDelegate.supportedLocales,
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () => showDesktopSettingsDialog(c),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('open'));
    // The page waits on a real preferences read. A fixed wait is too short on
    // a loaded machine, so poll up to 5 s and stop when the page shows.
    for (var i = 0; i < 50; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      if (find.byType(HelpScreenBody).evaluate().isNotEmpty) break;
    }
    expect(find.byType(HelpScreenBody), findsOneWidget);

    Navigator.of(tester.element(find.byType(DesktopSettingsDialog))).pop();
    await tester.pump();
  });

  testWidgets('opening with a category goes to that category', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // Another page is saved: the page asked for must win over it.
    SharedPreferences.setMockInitialValues({'settings_last_category': 'general'});
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizationsDelegate.supportedLocales,
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () => showDesktopSettingsDialog(c, categoryId: 'help'),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('open'));
    for (var i = 0; i < 50; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      if (find.byType(HelpScreenBody).evaluate().isNotEmpty) break;
    }
    expect(find.byType(HelpScreenBody), findsOneWidget);

    Navigator.of(tester.element(find.byType(DesktopSettingsDialog))).pop();
    await tester.pump();
  });

  testWidgets('asking for another category switches the open window', (
    tester,
  ) async {
    final key = GlobalKey<DesktopSettingsDialogState>();
    await show(
      tester,
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: AppLocalizationsDelegate.supportedLocales,
        localizationsDelegates: const [AppLocalizationsDelegate()],
        home: Scaffold(
          body: DesktopSettingsDialog(
            key: key,
            categories: pages(),
            sidebarWidth: 230,
          ),
        ),
      ),
    );
    expect(find.text('body One'), findsOneWidget);

    key.currentState!.selectCategory('three');
    await tester.pump();
    expect(find.text('body Three'), findsOneWidget);

    // A page the window does not have leaves it where it is.
    key.currentState!.selectCategory('nope');
    await tester.pump();
    expect(find.text('body Three'), findsOneWidget);
  });

  testWidgets('a second open with a page switches the window that is up', (
    tester,
  ) async {
    desktop(tester);
    late BuildContext opener;
    await tester.pumpWidget(appHost((c) => opener = c));
    await tester.pump(const Duration(milliseconds: 100));

    unawaited(showDesktopSettingsDialog(opener));
    await until(tester, find.byType(DesktopSettingsDialog));
    expect(find.byType(HelpScreenBody), findsNothing);
    final window = tester.state(find.byType(DesktopSettingsDialog));

    // The window is up: this must switch it, not add or reopen one.
    unawaited(showDesktopSettingsDialog(opener, categoryId: 'help'));
    await until(tester, find.byType(HelpScreenBody));
    expect(find.byType(DesktopSettingsDialog), findsOneWidget);
    expect(tester.state(find.byType(DesktopSettingsDialog)), same(window));

    Navigator.of(tester.element(find.byType(DesktopSettingsDialog))).pop();
    await tester.pump();
  });

  testWidgets('a window torn down without closing does not lock Settings', (
    tester,
  ) async {
    desktop(tester);
    late BuildContext opener;
    await tester.pumpWidget(appHost((c) => opener = c));
    await tester.pump(const Duration(milliseconds: 100));

    unawaited(showDesktopSettingsDialog(opener));
    await until(tester, find.byType(DesktopSettingsDialog));

    // The app's window is replaced while Settings is up. The window is never
    // closed, so its close future never runs.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();

    await tester.pumpWidget(appHost((c) => opener = c));
    await tester.pump(const Duration(milliseconds: 100));
    unawaited(showDesktopSettingsDialog(opener));
    await until(tester, find.byType(DesktopSettingsDialog));

    Navigator.of(tester.element(find.byType(DesktopSettingsDialog))).pop();
    await tester.pump();
  });

  testWidgets('a second open while settings are up does not stack another', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizationsDelegate.supportedLocales,
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () {
                showDesktopSettingsDialog(c);
                showDesktopSettingsDialog(c);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('open'));
    for (var i = 0; i < 50; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      if (find.byType(DesktopSettingsDialog).evaluate().isNotEmpty) break;
    }
    expect(find.byType(DesktopSettingsDialog), findsOneWidget);

    Navigator.of(tester.element(find.byType(DesktopSettingsDialog))).pop();
    await tester.pump();
  });

  testWidgets('a saved page that is not in the list opens the first page', (
    tester,
  ) async {
    await show(tester, window(initialId: 'tts'));
    expect(find.text('body One'), findsOneWidget);
  });
}
