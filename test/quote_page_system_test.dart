import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/features/settings/screens/reading_options_screen.dart';

void main() {
  testWidgets('picking a page system changes the citation template', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 6000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final notifier = SettingsNotifier(null);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [settingsProvider.overrideWith((ref) => notifier)],
        child: MaterialApp(
          supportedLocales: AppLocalizationsDelegate.supportedLocales,
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const ReadingOptionsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> pick(String from, String to) async {
      // The quote section's dropdown is the last one on the screen.
      await tester.tap(
        find
            .descendant(
              of: find.byType(PopupMenuButton<String>),
              matching: find.text(from),
            )
            .last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(to).last);
      await tester.pumpAndSettle();
    }

    await pick('VRI', 'PTS');
    expect(
      // ignore: invalid_use_of_protected_member
      notifier.state.quoteTemplate,
      '- {book_name} > {heading} PTS p.{pts_page}',
    );

    // The dropdown follows a preset, too.
    await tester.tap(find.text('Thai Short'));
    await tester.pumpAndSettle();
    await pick('Thai', 'VRI');
    // ignore: invalid_use_of_protected_member
    expect(notifier.state.quoteTemplate, '- {book_id} VRI p.{vri_page}');

    // A template with two pages is not the dropdown's to change, and it says so.
    const note = 'Not used: the template does not name one page';
    expect(find.text(note), findsNothing);
    await notifier.setQuoteTemplate('PTS p.{pts_page} VRI p.{vri_page}');
    await tester.pumpAndSettle();
    expect(find.text(note), findsOneWidget);
  });
}
