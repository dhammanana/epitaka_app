// The typing box takes the cursor as soon as the chat opens. The desktop panel
// is built once and kept in a stack, so it takes the cursor when it is opened
// later (the shortcut, the tab). The mobile page and the reader sheet are built
// each time they open, so they take it at start.
library;

import 'package:drift/native.dart';
import 'package:epitaka/core/database/app_database.dart';
import 'package:epitaka/core/providers/app_db_provider.dart';
import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/features/ai_qa/screens/ai_qa_screen.dart';
import 'package:epitaka/shared/providers/vimamsa_panel_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase appDb;

  setUp(() {
    appDb = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() => appDb.close());

  Future<ProviderContainer> pumpPanel(
    WidgetTester tester, {
    bool panelMode = true,
    bool focusOnStart = false,
  }) async {
    final container = ProviderContainer(
      overrides: [
        appDbProvider.overrideWith((ref) async => appDb),
        settingsProvider.overrideWith((ref) => SettingsNotifier(null)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizationsDelegate.supportedLocales,
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: VimamsaScreen(
              panelMode: panelMode,
              focusOnStart: focusOnStart,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    return container;
  }

  bool typingBoxHasFocus(WidgetTester tester) {
    final field = tester.widget<TextField>(find.byType(TextField).first);
    return field.focusNode!.hasFocus;
  }

  testWidgets('opening the panel puts the cursor in the typing box', (
    tester,
  ) async {
    final container = await pumpPanel(tester);
    expect(typingBoxHasFocus(tester), isFalse);

    container.read(vimamsaOpenProvider.notifier).open();
    await tester.pump();
    await tester.pump();

    expect(typingBoxHasFocus(tester), isTrue);
  });

  testWidgets('closing the panel and opening it again focuses it again', (
    tester,
  ) async {
    final container = await pumpPanel(tester);
    container.read(vimamsaOpenProvider.notifier).open();
    await tester.pump();
    await tester.pump();
    // The user clicks elsewhere, then closes and reopens the panel.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    container.read(vimamsaOpenProvider.notifier).close();
    await tester.pump();
    container.read(vimamsaOpenProvider.notifier).open();
    await tester.pump();
    await tester.pump();

    expect(typingBoxHasFocus(tester), isTrue);
  });

  testWidgets('closing the panel takes the cursor out of the typing box', (
    tester,
  ) async {
    final container = await pumpPanel(tester);
    container.read(vimamsaOpenProvider.notifier).open();
    await tester.pump();
    await tester.pump();
    expect(typingBoxHasFocus(tester), isTrue);

    container.read(vimamsaOpenProvider.notifier).close();
    await tester.pump();
    await tester.pump();

    expect(typingBoxHasFocus(tester), isFalse);
  });

  testWidgets('a panel under another route does not grab the focus', (
    tester,
  ) async {
    final container = await pumpPanel(tester);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => const Scaffold(body: SizedBox())),
    );
    await tester.pumpAndSettle();

    container.read(vimamsaOpenProvider.notifier).open();
    await tester.pump();
    await tester.pump();

    final field = tester.widget<TextField>(
      find.byType(TextField, skipOffstage: false).first,
    );
    expect(field.focusNode!.hasFocus, isFalse);
  });

  testWidgets('a screen that is not the panel does not grab the focus', (
    tester,
  ) async {
    final container = await pumpPanel(tester, panelMode: false);
    container.read(vimamsaOpenProvider.notifier).open();
    await tester.pump();
    await tester.pump();

    expect(typingBoxHasFocus(tester), isFalse);
  });

  testWidgets('the mobile page has the cursor in the typing box at start', (
    tester,
  ) async {
    await pumpPanel(tester, panelMode: false, focusOnStart: true);
    expect(typingBoxHasFocus(tester), isTrue);
  });

  testWidgets('the reader sheet has the cursor in the typing box at start', (
    tester,
  ) async {
    await pumpPanel(tester, panelMode: true, focusOnStart: true);
    expect(typingBoxHasFocus(tester), isTrue);
  });

  testWidgets('the hidden desktop panel does not take the focus at start', (
    tester,
  ) async {
    await pumpPanel(tester, panelMode: true, focusOnStart: false);
    expect(typingBoxHasFocus(tester), isFalse);
  });
}
