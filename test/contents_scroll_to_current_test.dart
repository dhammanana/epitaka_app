/// Regression tests for "Contents opens on the section being read".
///
/// With the reader deep inside a long book (400 headings, currentParaId 350),
/// opening Contents must show the current heading with its top edge at the
/// centre of the list, highlighted as today. The lists are
/// `ScrollablePositionedList`s driven by `jumpListToRow`, so the old
/// fixed-52px `ScrollController` estimate (which landed far past the heading)
/// is gone.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import 'package:epitaka/core/models/app_models.dart';
import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/features/contents/providers/contents_provider.dart';
import 'package:epitaka/features/contents/screens/contents_screen.dart';
import 'package:epitaka/features/contents/widgets/contents_panel.dart';
import 'package:epitaka/features/reader/providers/reader_tabs_provider.dart';
import 'package:epitaka/shared/widgets/filter_list_nav.dart';

/// 400 headings with ascending paraIds — mirrors how `contentsProvider`
/// orders rows (`ORDER BY para_id`), which `_currentHeadingIndex` relies on.
List<HeadingInfo> _headings({bool long = false}) => [
  for (var i = 1; i <= 400; i++)
    HeadingInfo(
      bookId: 'dn1',
      paraId: i,
      level: 1,
      title: long ? 'Heading $i ${'long title ' * 14}' : 'Heading $i',
    ),
];

/// Minimal MaterialApp with the app's localization delegates installed
/// (the Contents UI calls [AppLocalizations.of]).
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

Widget _build(Widget child, {bool long = false}) {
  return ProviderScope(
    overrides: [
      contentsProvider('dn1').overrideWith((ref) async => _headings(long: long)),
      settingsProvider.overrideWith((ref) {
        final notifier = SettingsNotifier(null);
        notifier.state = const AppSettings();
        return notifier;
      }),
    ],
    child: _app(child),
  );
}

void main() {
  const targetTitle = 'Heading 350';

  /// Top edge of a row's [FilterNavRow] (the package centres the row; the
  /// text sits inside the row's vertical padding).
  double rowTop(WidgetTester tester, Finder text) => tester.getRect(
    find.ancestor(of: text, matching: find.byType(FilterNavRow)).first,
  ).top;

  group('Contents opens on the section being read', () {
    testWidgets('desktop panel: current heading centred and highlighted', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _build(
          const Scaffold(
            body: SizedBox(
              width: 300,
              child: ContentsPanel(bookId: 'dn1', currentParaId: 350),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final target = find.text(targetTitle);
      expect(target, findsOneWidget, reason: 'current heading must be built');

      // The package puts the ROW's top edge at the centre; the text sits
      // inside the row's vertical padding, so measure the row.
      final row = tester.getRect(
        find.ancestor(of: target, matching: find.byType(FilterNavRow)),
      );
      final list = tester.getRect(find.byType(ScrollablePositionedList));
      expect(row.top, closeTo(list.center.dy, 1.0), reason: 'row centred');

      final scheme = Theme.of(tester.element(target)).colorScheme;
      final style = tester.widget<Text>(target).style!;
      expect(style.color, scheme.primary, reason: 'current heading color');
      expect(style.fontWeight, FontWeight.w700, reason: 'current heading bold');
    });

    testWidgets('phone screen: current heading centred and highlighted', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _build(
          const ContentsScreen(bookId: 'dn1', currentParaId: 350),
          long: true,
        ),
      );
      await tester.pumpAndSettle();

      final target = find.textContaining('Heading 350 ');
      expect(target, findsOneWidget, reason: 'current heading must be built');

      // The package puts the ROW's top edge at the centre; the text sits
      // inside the row's vertical padding, so measure the row.
      final row = tester.getRect(
        find.ancestor(of: target, matching: find.byType(FilterNavRow)),
      );
      final list = tester.getRect(find.byType(ScrollablePositionedList));
      expect(row.top, closeTo(list.center.dy, 1.0), reason: 'row centred');

      final scheme = Theme.of(tester.element(target)).colorScheme;
      final style = tester.widget<Text>(target).style!;
      expect(style.color, scheme.primary, reason: 'current heading color');
      expect(style.fontWeight, FontWeight.w700, reason: 'current heading bold');
    });
  });

  group('Contents panel follows the reader across tabs and the filter', () {
    /// Container with two books (dn1, mn1; 400 headings each) and a panel
    /// that follows the active tab (no widget parameters), pumped at
    /// 1280×800 with the panel 300 px wide.
    Future<ProviderContainer> pumpTabbedPanel(WidgetTester tester) async {
      final container = ProviderContainer(
        overrides: [
          contentsProvider(
            'dn1',
          ).overrideWith((ref) async => _headings()),
          contentsProvider('mn1').overrideWith(
            (ref) async => [
              for (var i = 1; i <= 400; i++)
                HeadingInfo(
                  bookId: 'mn1',
                  paraId: i,
                  level: 1,
                  title: 'MN $i',
                ),
            ],
          ),
          settingsProvider.overrideWith((ref) {
            final notifier = SettingsNotifier(null);
            notifier.state = const AppSettings();
            return notifier;
          }),
        ],
      );
      addTearDown(container.dispose);

      container
          .read(readerTabsProvider.notifier)
          .openTab(ReaderTabInfo(bookId: 'dn1', bookName: 'DN'));

      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: _app(
            const Scaffold(
              body: SizedBox(width: 300, child: ContentsPanel()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('tab change puts the new book at its current heading', (
      tester,
    ) async {
      final container = await pumpTabbedPanel(tester);
      final tabs = container.read(readerTabsProvider.notifier);

      tabs.updateScrollOffset(0, 0, paraId: 350);
      await tester.pumpAndSettle();
      final list = tester.getRect(find.byType(ScrollablePositionedList));
      expect(
        rowTop(tester, find.text('Heading 350')),
        closeTo(list.center.dy, 1.0),
      );

      // Opening the second tab makes it the active tab (index 1).
      tabs.openTab(ReaderTabInfo(bookId: 'mn1', bookName: 'MN'));
      tabs.updateScrollOffset(1, 0, paraId: 120);
      await tester.pumpAndSettle();
      expect(
        rowTop(tester, find.text('MN 120')),
        closeTo(list.center.dy, 1.0),
        reason: 'the list moves to the new book at its current heading',
      );
    });

    testWidgets('a reader scroll in the same book is not a jump', (
      tester,
    ) async {
      final container = await pumpTabbedPanel(tester);
      final tabs = container.read(readerTabsProvider.notifier);

      tabs.updateScrollOffset(0, 0, paraId: 350);
      await tester.pumpAndSettle();
      final list = tester.getRect(find.byType(ScrollablePositionedList));
      expect(
        rowTop(tester, find.text('Heading 350')),
        closeTo(list.center.dy, 1.0),
      );

      // Change to the MN tab first, then scroll within it: the highlight
      // follows, the list must not move (spec 1.5).
      tabs.openTab(ReaderTabInfo(bookId: 'mn1', bookName: 'MN'));
      tabs.updateScrollOffset(1, 0, paraId: 120);
      await tester.pumpAndSettle();

      tabs.updateScrollOffset(1, 0, paraId: 125);
      await tester.pumpAndSettle();

      final target = find.text('MN 125');
      final scheme = Theme.of(tester.element(target)).colorScheme;
      final style = tester.widget<Text>(target).style!;
      expect(style.color, scheme.primary, reason: 'highlight follows');
      expect(style.fontWeight, FontWeight.w700);
      expect(
        rowTop(tester, find.text('MN 120')),
        closeTo(list.center.dy, 1.0),
        reason: 'the list has not moved',
      );
    });

    testWidgets('clearing the filter returns to the current heading', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _build(
          const Scaffold(
            body: SizedBox(
              width: 300,
              child: ContentsPanel(bookId: 'dn1', currentParaId: 350),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final list = tester.getRect(find.byType(ScrollablePositionedList));

      await tester.enterText(find.byType(TextField), '3');
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();

      expect(
        rowTop(tester, find.text('Heading 350')),
        closeTo(list.center.dy, 1.0),
        reason: 'the tree returns at the current heading, not at the top',
      );
    });

    testWidgets('a collapse or expand elsewhere is not a jump', (
      tester,
    ) async {
      // Every 10th heading (1, 11, 21, …) has nine children to collapse.
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            contentsProvider('dn1').overrideWith(
              (ref) async => [
                for (var i = 1; i <= 400; i++)
                  HeadingInfo(
                    bookId: 'dn1',
                    paraId: i,
                    level: i % 10 == 1 ? 1 : 2,
                    title: 'Heading $i',
                  ),
              ],
            ),
            settingsProvider.overrideWith((ref) {
              final notifier = SettingsNotifier(null);
              notifier.state = const AppSettings();
              return notifier;
            }),
          ],
          child: _app(
            const Scaffold(
              body: SizedBox(
                width: 300,
                child: ContentsPanel(bookId: 'dn1', currentParaId: 155),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final current = find.text('Heading 155');
      expect(current, findsOneWidget);

      // Scroll by hand until Heading 191 (a parent) is in view and the
      // current row is gone; a re-jump would bring it back.
      final parent = find.text('Heading 191');
      for (var i = 0;
          i < 10 && (parent.evaluate().isEmpty || current.evaluate().isNotEmpty);
          i++) {
        await tester.drag(
          find.byType(ScrollablePositionedList),
          const Offset(0, -300),
        );
        await tester.pumpAndSettle();
      }
      expect(parent, findsOneWidget);
      expect(current, findsNothing);
      final parentTop = tester.getRect(parent).top;
      final toggle = find.descendant(
        of: find.ancestor(of: parent, matching: find.byType(FilterNavRow)),
        matching: find.byType(Icon),
      );

      await tester.tap(toggle.first);
      await tester.pumpAndSettle();
      expect(find.text('Heading 192'), findsNothing, reason: 'collapsed');
      expect(current, findsNothing, reason: 'a collapse is not a jump');
      expect(tester.getRect(parent).top, parentTop);

      await tester.tap(toggle.first);
      await tester.pumpAndSettle();
      expect(find.text('Heading 192'), findsOneWidget, reason: 'expanded');
      expect(current, findsNothing, reason: 'an expand is not a jump');
      expect(tester.getRect(parent).top, parentTop);
    });

    testWidgets('Down arrow from the box keeps the selected row in view', (
      tester,
    ) async {
      // The selection starts at row 0, so the walk can only keep the
      // selected row in view when the list is at its top (adjacent rows
      // are built and FilterNavRow's ensureVisible scrolls to each). With
      // the list jumped to row 350 the selected rows 1–45 are never built —
      // equally true of the old ListView — so this walks from the top.
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _build(
          const Scaffold(
            body: SizedBox(width: 300, child: ContentsPanel(bookId: 'dn1')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Heading');
      await tester.pump();
      for (var i = 0; i < 45; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      await tester.pumpAndSettle();

      // The first Down leaves the box for row 0; the next 44 walk down, so
      // row 44 is selected — the walk must have moved, not just stayed on
      // a visible row.
      final selected = find.byWidgetPredicate(
        (w) => w is FilterNavRow && w.selected,
      );
      expect(selected, findsOneWidget);
      expect(
        find.descendant(of: selected, matching: find.text('Heading 45')),
        findsOneWidget,
        reason: '45 Downs select the 45th found heading',
      );
      final list = tester.getRect(find.byType(ScrollablePositionedList));
      final rect = tester.getRect(selected);
      expect(rect.top, greaterThanOrEqualTo(list.top));
      expect(rect.bottom, lessThanOrEqualTo(list.bottom));
    });

    testWidgets('a tab without a position, then back: the list returns to '
        'the first book\'s heading', (tester) async {
      final container = await pumpTabbedPanel(tester);
      final tabs = container.read(readerTabsProvider.notifier);
      tabs.updateScrollOffset(0, 0, paraId: 350);
      await tester.pumpAndSettle();
      final list = tester.getRect(find.byType(ScrollablePositionedList));

      // A second book whose tab has no reader position: nothing to jump to,
      // and the first book must still jump when the user returns to it.
      tabs.openTab(ReaderTabInfo(bookId: 'mn1', bookName: 'MN'));
      await tester.pumpAndSettle();
      expect(find.text('MN 1'), findsOneWidget);

      tabs.openTab(ReaderTabInfo(bookId: 'dn1', bookName: 'DN'));
      await tester.pumpAndSettle();
      expect(
        rowTop(tester, find.text('Heading 350')),
        closeTo(list.center.dy, 1.0),
        reason: 'coming back re-jumps to the book\'s current heading',
      );
    });
  });
}
