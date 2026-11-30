/// Regression tests for "Outline opens on the section being read".
///
/// The Outline has a current section — the item with the greatest `paraId`
/// at or below the reader's paragraph — and opens with that row's top edge
/// at the list's centre, marked (title in `colorScheme.primary`, weight
/// 700), in the desktop panel and on the phone screen. The phone screen
/// gets the reader's paragraph through the route
/// (`/outline/:bookId?bookName=…&currentParaId=<id>`).
library;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import 'package:epitaka/core/models/app_models.dart';
import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/features/contents/providers/contents_provider.dart';
import 'package:epitaka/features/contents/widgets/contents_panel.dart';
import 'package:epitaka/features/outline/models/outline_models.dart';
import 'package:epitaka/features/outline/providers/outline_provider.dart';
import 'package:epitaka/features/outline/screens/outline_screen.dart';
import 'package:epitaka/features/outline/widgets/outline_panel.dart';
import 'package:epitaka/features/reader/providers/reader_tabs_provider.dart';
import 'package:epitaka/router/app_router.dart';
import 'package:epitaka/shared/widgets/filter_list_nav.dart';

/// 4 groups × [perGroup] items; item `i` (0-based, over all groups) has
/// `paraId: i * 2`. Titles are translated (plain `Text` rows).
List<OutlineGroup> _groups({
  required String prefix,
  bool long = false,
  int perGroup = 100,
}) => [
  for (var g = 0; g < 4; g++)
    OutlineGroup(
      title: 'Group ${g + 1}',
      suttas: [
        OutlineSutta(
          title: 'Sutta ${g + 1}',
          items: [
            for (var k = 0; k < perGroup; k++)
              OutlineItem(
                paraId: (g * perGroup + k) * 2,
                sectionEnd: (g * perGroup + k) * 2 + 1,
                title: long
                    ? '$prefix ${g * perGroup + k} ${'long title ' * 14}'
                    : '$prefix ${g * perGroup + k}',
                level: 10,
                translated: true,
              ),
          ],
        ),
      ],
    ),
];

Widget _app(Widget home) {
  return MaterialApp(
    supportedLocales: AppLocalizationsDelegate.supportedLocales,
    localizationsDelegates: const [
      AppLocalizationsDelegate(),
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: home,
  );
}

Override _settings() => settingsProvider.overrideWith((ref) {
  final notifier = SettingsNotifier(null);
  notifier.state = const AppSettings();
  return notifier;
});

void main() {
  group('route', () {
    testWidgets('/outline/:bookId parses currentParaId', (tester) async {
      final router = buildRouter();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            outlineProvider('dn1').overrideWith(
              (ref) async => _groups(prefix: 'Section'),
            ),
            _settings(),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            supportedLocales: AppLocalizationsDelegate.supportedLocales,
            localizationsDelegates: const [
              AppLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
          ),
        ),
      );
      router.go('/outline/dn1?bookName=DN&currentParaId=350');
      await tester.pumpAndSettle();
      expect(
        tester.widget<OutlineScreen>(find.byType(OutlineScreen)).currentParaId,
        350,
      );
    });

    testWidgets('/outline/:bookId without the parameter opens as before', (
      tester,
    ) async {
      final router = buildRouter();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            outlineProvider('dn1').overrideWith(
              (ref) async => _groups(prefix: 'Section'),
            ),
            _settings(),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            supportedLocales: AppLocalizationsDelegate.supportedLocales,
            localizationsDelegates: const [
              AppLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
          ),
        ),
      );
      router.go('/outline/dn1');
      await tester.pumpAndSettle();
      expect(
        tester.widget<OutlineScreen>(find.byType(OutlineScreen)).currentParaId,
        isNull,
      );
    });

    final headings = [
      for (var i = 1; i <= 400; i++)
        HeadingInfo(bookId: 'dn1', paraId: i, level: 1, title: 'Heading $i'),
    ];

    testWidgets('the Contents screen\'s Outline button passes its paragraph', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final router = buildRouter();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            contentsProvider('dn1').overrideWith((ref) async => headings),
            outlineProvider('dn1').overrideWith(
              (ref) async => _groups(prefix: 'Section'),
            ),
            _settings(),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            supportedLocales: AppLocalizationsDelegate.supportedLocales,
            localizationsDelegates: const [
              AppLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
          ),
        ),
      );
      router.go('/contents/dn1?bookName=DN&currentParaId=350');
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.account_tree_outlined));
      await tester.pumpAndSettle();
      expect(
        tester.widget<OutlineScreen>(find.byType(OutlineScreen)).currentParaId,
        350,
      );
    });

    testWidgets('the Contents panel\'s Outline button passes its paragraph '
        'off the desktop', (tester) async {
      // Under the desktop width the button pushes a route instead of
      // switching the sidebar.
      tester.view.physicalSize = const Size(420, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      String? pushed;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(
              body: SizedBox(
                width: 300,
                child: ContentsPanel(bookId: 'dn1', currentParaId: 350),
              ),
            ),
          ),
          GoRoute(
            path: '/outline/:bookId',
            builder: (context, state) {
              pushed = state.uri.toString();
              return const SizedBox();
            },
          ),
        ],
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            contentsProvider('dn1').overrideWith((ref) async => headings),
            _settings(),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            supportedLocales: AppLocalizationsDelegate.supportedLocales,
            localizationsDelegates: const [
              AppLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.account_tree_outlined));
      await tester.pumpAndSettle();
      expect(pushed, isNotNull, reason: 'the button pushes the Outline');
      expect(Uri.parse(pushed!).queryParameters['currentParaId'], '350');
    });
  });

  group('current section', () {
    /// The package centres the ROW (the [FilterNavRow]); measure that.
    double rowTop(WidgetTester tester, Finder text) => tester.getRect(
      find.ancestor(of: text, matching: find.byType(FilterNavRow)).first,
    ).top;

    double listCentre(WidgetTester tester) => tester
        .getRect(find.byType(ScrollablePositionedList))
        .center
        .dy;

    /// The marked row: title in `colorScheme.primary`, weight 700.
    void expectMarked(WidgetTester tester, Finder text, {bool marked = true}) {
      final scheme = Theme.of(tester.element(text)).colorScheme;
      final style = tester.widget<Text>(text).style!;
      expect(
        style.color == scheme.primary && style.fontWeight == FontWeight.w700,
        marked,
        reason: marked ? 'current row is marked' : 'row is not marked',
      );
    }

    /// Item tiles in the panel/screen marked as current.
    int markedTiles(WidgetTester tester) => tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(ScrollablePositionedList),
            matching: find.byType(Text),
          ),
        )
        .where(
          (t) =>
              t.style?.color ==
              Theme.of(tester.element(find.byType(ScrollablePositionedList)))
                  .colorScheme
                  .primary &&
              t.style?.fontWeight == FontWeight.w700,
        )
        .length;

    /// Panel that follows the active tab, with `dn1` open at [paraId].
    Future<ProviderContainer> pumpPanel(
      WidgetTester tester, {
      required int paraId,
      int perGroup = 100,
    }) async {
      final container = ProviderContainer(
        overrides: [
          outlineProvider(
            'dn1',
          ).overrideWith(
            (ref) async => _groups(prefix: 'Section', perGroup: perGroup),
          ),
          outlineProvider('mn1').overrideWith(
            (ref) async => _groups(prefix: 'MN', perGroup: perGroup),
          ),
          _settings(),
        ],
      );
      addTearDown(container.dispose);
      final tabs = container.read(readerTabsProvider.notifier);
      tabs.openTab(const ReaderTabInfo(bookId: 'dn1', bookName: 'DN'));
      tabs.updateScrollOffset(0, 0, paraId: paraId);

      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: _app(
            const Scaffold(
              body: SizedBox(width: 300, child: OutlinePanel()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('(a) panel: current section centred and marked', (
      tester,
    ) async {
      await pumpPanel(tester, paraId: 700); // item 350
      final target = find.text('Section 350');
      expect(target, findsOneWidget);
      expect(rowTop(tester, target), closeTo(listCentre(tester), 1.0));
      expectMarked(tester, target);
      expect(markedTiles(tester), 1);
    });

    testWidgets('(b) phone screen: current section centred and marked', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            outlineProvider('dn1').overrideWith(
              (ref) async => _groups(prefix: 'Section', long: true),
            ),
            _settings(),
          ],
          child: _app(
            const OutlineScreen(
              bookId: 'dn1',
              bookName: 'DN',
              currentParaId: 700,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final target = find.textContaining('Section 350 ');
      expect(target, findsOneWidget);
      expect(rowTop(tester, target), closeTo(listCentre(tester), 1.0));
      expectMarked(tester, target);
    });

    testWidgets('(c) panel: tab change puts the new book at its section', (
      tester,
    ) async {
      final container = await pumpPanel(tester, paraId: 700);
      final tabs = container.read(readerTabsProvider.notifier);
      tabs.openTab(const ReaderTabInfo(bookId: 'mn1', bookName: 'MN'));
      tabs.updateScrollOffset(1, 0, paraId: 240); // MN item 120
      await tester.pumpAndSettle();
      final target = find.text('MN 120');
      expect(target, findsOneWidget);
      expect(rowTop(tester, target), closeTo(listCentre(tester), 1.0));
      expectMarked(tester, target);
    });

    testWidgets('(d) screen: no position, list at its top, nothing marked', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            outlineProvider('dn1').overrideWith(
              (ref) async => _groups(prefix: 'Section'),
            ),
            _settings(),
          ],
          child: _app(const OutlineScreen(bookId: 'dn1')),
        ),
      );
      await tester.pumpAndSettle();
      final list = tester.getRect(find.byType(ScrollablePositionedList));
      // The screen's list has no top padding: the first row (the Group 1
      // header) sits at the list's top, and the first section follows.
      expect(
        tester.getRect(find.text('Group 1')).top,
        closeTo(list.top, 24.0),
      );
      expect(find.text('Section 0'), findsOneWidget);
      expectMarked(tester, find.text('Section 0'), marked: false);
      expect(markedTiles(tester), 0);
    });

    testWidgets('(e) panel: a collapsed current row is not jumped to', (
      tester,
    ) async {
      // 30 items per group, so Group 2's header is near the centred row.
      await pumpPanel(tester, paraId: 64, perGroup: 30); // item 32, group 2
      expect(find.text('Section 32'), findsOneWidget);
      await tester.tap(find.text('Group 2'));
      await tester.pumpAndSettle();
      expect(find.text('Section 32'), findsNothing);
      expect(find.text('Section 0'), findsNothing, reason: 'no jump to top');

      // The collapsed header is the only chevron_right.
      await tester.tap(
        find
            .descendant(
              of: find.byType(OutlinePanel),
              matching: find.byIcon(Icons.chevron_right),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Section 32'), findsOneWidget);
    });

    testWidgets('(g) panel: a jump that could not run stays due', (
      tester,
    ) async {
      // Group 1's header is 22 rows above the centred row: scroll back up
      // by hand (a user scroll sets no jump due). After the tab change the
      // panel's list remounts through its loading state and starts at the
      // top, so the collapsed header is then in view to expand.
      final container = await pumpPanel(tester, paraId: 40, perGroup: 30);
      expect(find.text('Section 20'), findsOneWidget); // item 20, group 1
      final header = find.text('Group 1');
      for (var i = 0; i < 10 && header.evaluate().isEmpty; i++) {
        await tester.drag(find.byType(ScrollablePositionedList), const Offset(0, 500));
        await tester.pumpAndSettle();
      }
      expect(header, findsOneWidget);
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(find.text('Section 20'), findsNothing);

      final tabs = container.read(readerTabsProvider.notifier);
      tabs.openTab(const ReaderTabInfo(bookId: 'mn1', bookName: 'MN'));
      tabs.updateScrollOffset(1, 0, paraId: 40); // MN 20, group still closed
      await tester.pumpAndSettle();
      expect(find.text('MN 20'), findsNothing);

      // The collapsed header is the only chevron_right.
      await tester.tap(
        find
            .descendant(
              of: find.byType(OutlinePanel),
              matching: find.byIcon(Icons.chevron_right),
            )
            .first,
      );
      await tester.pumpAndSettle();
      final target = find.text('MN 20');
      expect(target, findsOneWidget);
      expect(rowTop(tester, target), closeTo(listCentre(tester), 1.0));
    });

    testWidgets('(h) panel: a tab without a position, then back: the list '
        'returns to the first book\'s section', (tester) async {
      final container = await pumpPanel(tester, paraId: 700);
      final tabs = container.read(readerTabsProvider.notifier);
      final centre = listCentre(tester);

      // A second book whose tab has no reader position: nothing to jump to,
      // and the first book must still jump when the user returns to it.
      tabs.openTab(const ReaderTabInfo(bookId: 'mn1', bookName: 'MN'));
      await tester.pumpAndSettle();
      expect(find.text('MN 0'), findsOneWidget);

      tabs.openTab(const ReaderTabInfo(bookId: 'dn1', bookName: 'DN'));
      await tester.pumpAndSettle();
      expect(
        rowTop(tester, find.text('Section 350')),
        closeTo(centre, 1.0),
        reason: 'coming back re-jumps to the book\'s current section',
      );
    });

    testWidgets('(i) panel: a collapse or expand elsewhere is not a jump', (
      tester,
    ) async {
      // Scroll by hand until Group 3's header is in view and the current
      // row (Section 32, group 2) is gone; a re-jump would bring it back.
      await pumpPanel(tester, paraId: 64, perGroup: 30);
      final header = find.text('Group 3');
      final current = find.text('Section 32');
      for (var i = 0;
          i < 10 && (header.evaluate().isEmpty || current.evaluate().isNotEmpty);
          i++) {
        await tester.drag(
          find.byType(ScrollablePositionedList),
          const Offset(0, -300),
        );
        await tester.pumpAndSettle();
      }
      expect(header, findsOneWidget);
      expect(current, findsNothing);
      final headerTop = tester.getRect(header).top;

      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(current, findsNothing, reason: 'a collapse is not a jump');
      expect(tester.getRect(header).top, headerTop);

      // The collapsed header is the only chevron_right.
      await tester.tap(
        find
            .descendant(
              of: find.byType(OutlinePanel),
              matching: find.byIcon(Icons.chevron_right),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(current, findsNothing, reason: 'an expand is not a jump');
      expect(tester.getRect(header).top, headerTop);
    });

    testWidgets('(j) panel: clearing the filter jumps back', (tester) async {
      await pumpPanel(tester, paraId: 700); // item 350
      final centre = listCentre(tester);

      await tester.enterText(find.byType(TextField), 'Section 35');
      await tester.pumpAndSettle();
      expectMarked(tester, find.text('Section 350'));

      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      final target = find.text('Section 350');
      expect(target, findsOneWidget);
      expect(rowTop(tester, target), closeTo(centre, 1.0));
    });

    testWidgets('(f) screen: searching marks the row, no jump; clearing '
        'jumps back', (tester) async {
      tester.view.physicalSize = const Size(420, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            outlineProvider('dn1').overrideWith(
              (ref) async => _groups(prefix: 'Section'),
            ),
            _settings(),
          ],
          child: _app(
            const OutlineScreen(
              bookId: 'dn1',
              bookName: 'DN',
              currentParaId: 700,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final centre = listCentre(tester);

      await tester.enterText(find.byType(TextField), 'Section 35');
      await tester.pumpAndSettle();
      // Section 35 and Section 350–359.
      expect(find.byType(FilterNavRow), findsNWidgets(11));
      expectMarked(tester, find.text('Section 350'));
      final list = tester.getRect(find.byType(ScrollablePositionedList));
      // Inside the list: the box's EditableText holds the same text.
      expect(
        tester
            .getRect(
              find.descendant(
                of: find.byType(ScrollablePositionedList),
                matching: find.text('Section 35'),
              ),
            )
            .top,
        lessThanOrEqualTo(list.top + 24),
        reason: 'no jump while searching',
      );

      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      final target = find.text('Section 350');
      expect(target, findsOneWidget);
      expect(rowTop(tester, target), closeTo(centre, 1.0));
    });
  });
}
