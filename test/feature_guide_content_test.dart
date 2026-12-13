/// Tests for the Feature Guide content and screen.
///
/// Covers: every guide text key existing in every language table (a missing
/// key silently falls back to English for that language), the desktop-only
/// section staying hidden on non-desktop platforms, and steps with a route
/// showing their Open affordance.

library;

import 'dart:io' show Platform;

import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/core/utils/l10n/app_strings.dart';
import 'package:epitaka/features/guide/feature_guide_content.dart';
import 'package:epitaka/features/guide/models/feature_guide_section.dart';
import 'package:epitaka/features/guide/screens/feature_guide_screen.dart';
import 'package:epitaka/features/guide/widgets/feature_guide_section_card.dart';
import 'package:epitaka/features/reader/providers/reader_tabs_provider.dart';
import 'package:epitaka/features/settings/screens/help_screen.dart';
import 'package:epitaka/features/settings/widgets/desktop_settings_dialog.dart';
import 'package:epitaka/router/app_router.dart' show AppRoutes, buildRouter;
import 'package:epitaka/shared/providers/side_panel_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Set<String> allGuideKeys() {
    final keys = <String>{};
    for (final section in kFeatureGuideSections) {
      keys
        ..add(section.titleKey)
        ..add(section.descKey);
      for (final step in section.steps) {
        keys.add(step.textKey);
      }
    }
    return keys;
  }

  test('every guide key exists in every language table', () {
    final keys = allGuideKeys();
    expect(keys, isNotEmpty);

    for (final entry in AppStrings.all.entries) {
      final missing = keys.where((k) => !entry.value.containsKey(k));
      expect(
        missing,
        isEmpty,
        reason: '${entry.key}.dart is missing guide keys: ${missing.toList()}',
      );
    }
  });

  test('reader toolbar steps are wired for both phone and desktop', () {
    final toolbar = kFeatureGuideSections.firstWhere((s) => s.id == 'toolbar');
    FeatureGuideStep byText(String prefix) =>
        toolbar.steps.firstWhere((s) => s.textKey.startsWith(prefix));

    // Desktop opens a side panel / center tab; phones open a route instead.
    expect(byText('Contents').sidePanel, SidePanelType.contents);
    expect(byText('Contents').opensContents, isTrue);
    expect(byText('Outline').sidePanel, SidePanelType.outline);
    expect(byText('Outline').opensOutline, isTrue);
    expect(byText('Search').sidePanel, SidePanelType.search);
    expect(byText('Search').route, AppRoutes.search);
    expect(byText('Dictionary').sidePanel, SidePanelType.dictionary);
    expect(byText('Dictionary').route, AppRoutes.dictionary);
    expect(byText('Ask AI').opensVimamsa, isTrue);
    expect(byText('Bookmark').sidePanel, SidePanelType.annotations);
    expect(byText('Bookmark').route, AppRoutes.annotations);
    expect(byText('Display layout').opensDisplayLayout, isTrue);
  });

  test('find steps that open a dialog are wired on both platforms', () {
    final find = kFeatureGuideSections.firstWhere((s) => s.id == 'find');
    expect(
      find.steps
          .firstWhere((s) => s.textKey.startsWith('Go to sutta'))
          .opensGoToSutta,
      isTrue,
    );
  });

  testWidgets('the guide screen renders sections on mobile layout', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          supportedLocales: AppLocalizationsDelegate.supportedLocales,
          localizationsDelegates: const [AppLocalizationsDelegate()],
          home: const FeatureGuideScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Reader Toolbar'), findsOneWidget);
    expect(find.text('Find Anything'), findsOneWidget);
  });

  testWidgets('a side-panel step opens the panel and leaves the guide', (
    tester,
  ) async {
    const section = FeatureGuideSection(
      id: 'test',
      icon: Icons.search,
      titleKey: 'Test section',
      descKey: 'Test description.',
      steps: [
        FeatureGuideStep(
          icon: Icons.search,
          textKey: 'Contents step.',
          sidePanel: SidePanelType.contents,
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          supportedLocales: AppLocalizationsDelegate.supportedLocales,
          localizationsDelegates: const [AppLocalizationsDelegate()],
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      body: const FeatureGuideSectionCard(
                        section: section,
                        initiallyExpanded: true,
                      ),
                    ),
                  ),
                ),
                child: const Text('open guide'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open guide'));
    await tester.pumpAndSettle();
    expect(find.text('Contents step.'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.text('Contents step.')),
    );
    expect(container.read(sidePanelProvider).left.openPanel, isNull);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();

    expect(
      container.read(sidePanelProvider).left.openPanel,
      SidePanelType.contents,
    );
    // The guide route was popped, back to the home page.
    expect(find.text('open guide'), findsOneWidget);
    expect(find.text('Contents step.'), findsNothing);
  });

  testWidgets('a step with a route shows its Open affordance', (tester) async {
    // Synthetic section: two linked steps, one plain step. AnimatedCrossFade
    // keeps the collapsed steps in the widget tree, so a synthetic expanded
    // section is the only way to count Open rows deterministically.
    const section = FeatureGuideSection(
      id: 'test',
      icon: Icons.search,
      titleKey: 'Test section',
      descKey: 'Test description.',
      steps: [
        FeatureGuideStep(
          icon: Icons.search,
          textKey: 'Linked step one.',
          route: '/search',
        ),
        FeatureGuideStep(icon: Icons.search, textKey: 'Plain step.'),
        FeatureGuideStep(
          icon: Icons.search,
          textKey: 'Linked step two.',
          route: '/annotations',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: AppLocalizationsDelegate.supportedLocales,
        localizationsDelegates: const [AppLocalizationsDelegate()],
        home: Scaffold(
          body: const FeatureGuideSectionCard(
            section: section,
            initiallyExpanded: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Linked step one.'), findsOneWidget);
    expect(find.text('Plain step.'), findsOneWidget);
    // Only the two linked steps get a trailing chevron; the plain step does not.
    expect(find.byIcon(Icons.chevron_right), findsNWidgets(2));
  });

  testWidgets('on desktop a settings step opens that page in the window', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'settings_last_category': 'general',
    });
    const section = FeatureGuideSection(
      id: 'test',
      icon: Icons.search,
      titleKey: 'Test section',
      descKey: 'Test description.',
      steps: [
        FeatureGuideStep(
          icon: Icons.feedback_outlined,
          textKey: 'Feedback step.',
          route: AppRoutes.help,
        ),
      ],
    );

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
          home: const Scaffold(
            body: FeatureGuideSectionCard(
              section: section,
              initiallyExpanded: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // On desktop the Feedback page is a pane of the Settings window, not a
    // route of its own.
    await tester.tap(find.byIcon(Icons.chevron_right));
    for (
      var i = 0;
      i < 50 && find.byType(HelpScreenBody).evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(DesktopSettingsDialog), findsOneWidget);
    expect(find.byType(HelpScreenBody), findsOneWidget);

    Navigator.of(tester.element(find.byType(DesktopSettingsDialog))).pop();
    await tester.pump();
  }, skip: !(Platform.isLinux || Platform.isMacOS || Platform.isWindows));

  test('every route a step opens exists in the real router', () {
    final router = buildRouter();
    addTearDown(router.dispose);

    final routes = <String>{
      for (final section in kFeatureGuideSections)
        // The speech route only exists where speech is supported, and the
        // guide hides its steps there too.
        for (final step in section.visibleSteps)
          if (step.route != null) step.route!,
      // Opened through code, not through a static route.
      AppRoutes.contents,
      AppRoutes.outline,
      AppRoutes.library,
      AppRoutes.aiQa,
      AppRoutes.featureGuide,
    };
    expect(routes, isNotEmpty);

    for (final route in routes) {
      final path = route.replaceFirst(':bookId', 'dn1');
      expect(
        router.configuration.findMatch(Uri.parse(path)).isError,
        isFalse,
        reason: '$route is not a route in the app router',
      );
    }
  });

  test('the Android-only share step is left out on other platforms', () {
    final find = kFeatureGuideSections.firstWhere((s) => s.id == 'find');
    final hasShare = find.visibleSteps.any(
      (s) => s.textKey.startsWith('Share into'),
    );
    expect(hasShare, Platform.isAndroid);
    expect(find.steps.any((s) => s.textKey.startsWith('Share into')), isTrue);
  });

  testWidgets('Contents on a phone opens with the book name and place', (
    tester,
  ) async {
    const section = FeatureGuideSection(
      id: 'test',
      icon: Icons.search,
      titleKey: 'Test section',
      descKey: 'Test description.',
      steps: [
        FeatureGuideStep(
          icon: Icons.search,
          textKey: 'Contents step.',
          opensContents: true,
        ),
      ],
    );

    Uri? opened;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(
            body: FeatureGuideSectionCard(
              section: section,
              initiallyExpanded: true,
            ),
          ),
        ),
        GoRoute(
          path: '/contents/:bookId',
          builder: (_, state) {
            opened = state.uri;
            return const Scaffold(body: Text('contents screen'));
          },
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          readerTabsProvider.overrideWith(
            (ref) => ReaderTabsNotifier(
              const ReaderTabsState(
                tabs: [
                  ReaderTabInfo(
                    bookId: 'dn1',
                    bookName: 'Brahmajāla Sutta',
                    currentParaId: 42,
                  ),
                ],
              ),
            ),
          ),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          supportedLocales: AppLocalizationsDelegate.supportedLocales,
          localizationsDelegates: const [AppLocalizationsDelegate()],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();

    expect(find.text('contents screen'), findsOneWidget);
    expect(opened?.pathSegments, ['contents', 'dn1']);
    expect(opened?.queryParameters['bookName'], 'Brahmajāla Sutta');
    expect(opened?.queryParameters['currentParaId'], '42');
  });
}
