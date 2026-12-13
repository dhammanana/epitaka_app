/// A tab restore lands where the book was left, also when the paragraph
/// being read (the tab's stored id) is not the topmost visible one.
///
/// The tab's saved offset is the top paragraph's index plus its leading
/// edge. Restoring by the stored id with that edge moved the view down by
/// the top paragraph's height: after a jump from Contents, a tab switch
/// and back left the heading off the top.
///
/// Inside a paragraph taller than the list, the top edge can sit more than
/// one list height above the top. Index plus edge, rebuilt with `ceil`, then
/// named the paragraph before, and the tab came back at its end.
library;

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import 'package:epitaka/core/database/epitaka_database.dart';
import 'package:epitaka/core/providers/database_provider.dart';
import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/features/reader/providers/reader_tabs_provider.dart';
import 'package:epitaka/router/app_router.dart';

const _paraCount = 120;

Future<EpitakaDatabase> _seedDatabase() async {
  final db = EpitakaDatabase(NativeDatabase.memory());

  await db.customStatement(
    'CREATE TABLE books ('
    'id INTEGER PRIMARY KEY AUTOINCREMENT, ref_id INTEGER, vri_id TEXT, '
    'book_id TEXT, category TEXT, nikaya TEXT, sub_nikaya TEXT, '
    'book_name TEXT, description TEXT, mula_ref TEXT, attha_ref TEXT, '
    'tika_ref TEXT, para_id INTEGER, chapter_len INTEGER)',
  );
  await db.customStatement(
    'CREATE TABLE headings ('
    'book_id TEXT NOT NULL, para_id INTEGER NOT NULL, level INTEGER, '
    'title TEXT, chapter_len INTEGER, parent INTEGER, sc_id TEXT, '
    'PRIMARY KEY (book_id, para_id))',
  );
  await db.customStatement(
    'CREATE TABLE sentences ('
    'book_id TEXT NOT NULL, para_id INTEGER NOT NULL, line_id INTEGER NOT NULL, '
    'vripara TEXT, thaipage TEXT, vripage TEXT, ptspage TEXT, mypage TEXT, '
    'pali TEXT, PRIMARY KEY (book_id, para_id, line_id))',
  );

  for (final bookId in ['dn1', 'dn2']) {
    await db.into(db.books).insert(
          BooksCompanion.insert(bookId: bookId, bookName: Value(bookId)),
        );
    for (var i = 1; i <= _paraCount; i++) {
      if (i % 5 == 0) {
        await db.into(db.headings).insert(
              HeadingsCompanion.insert(
                bookId: bookId,
                paraId: i,
                title: Value('Heading $i'),
                level: const Value(1),
              ),
            );
      }
      // Para 50 is taller than the list, for the long-paragraph test.
      for (var line = 1; line <= (i == 50 ? 120 : 2); line++) {
        await db.into(db.sentences).insert(
              SentencesCompanion.insert(
                bookId: bookId,
                paraId: i,
                lineId: line,
                pali: Value('pāli text paragraph $i line $line'),
              ),
            );
      }
    }
  }
  return db;
}

void main() {
  late EpitakaDatabase db;

  setUp(() async {
    db = await _seedDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  Future<ProviderContainer> pumpReader(
    WidgetTester tester,
    ReaderTabInfo tab,
  ) async {
    final container = ProviderContainer(
      overrides: [
        epitakaDbProvider.overrideWith((ref) async => db),
        settingsProvider.overrideWith((ref) {
          final notifier = SettingsNotifier(null);
          notifier.state = const AppSettings(showTranslation: false);
          return notifier;
        }),
      ],
    );
    addTearDown(container.dispose);
    container.read(readerTabsProvider.notifier).openTab(tab);

    tester.view.physicalSize = const Size(420, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final router = buildRouter();
    router.go('/reader');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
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
    return container;
  }

  /// The drawn positions of the reader list, sorted by leading edge.
  List<ItemPosition> drawn(WidgetTester tester) {
    for (final list in tester.widgetList<ScrollablePositionedList>(
      find.byType(ScrollablePositionedList),
    )) {
      final positions = list.itemPositionsNotifier?.itemPositions.value;
      if (positions != null && positions.isNotEmpty) {
        return positions.where((p) => p.itemTrailingEdge > 0).toList()
          ..sort((a, b) => a.itemLeadingEdge.compareTo(b.itemLeadingEdge));
      }
    }
    fail('no reader list with positions');
  }

  ItemPosition at(WidgetTester tester, int index) =>
      drawn(tester).firstWhere((p) => p.index == index);

  /// The height in pixels of the reader list that is drawn.
  double listHeight(WidgetTester tester) {
    for (final e in find.byType(ScrollablePositionedList).evaluate()) {
      final box = e.renderObject! as RenderBox;
      if (box.hasSize && box.size.height > 0) return box.size.height;
    }
    fail('no reader list with a size');
  }

  testWidgets(
      'a saved tab whose reading paragraph is below the top one opens at '
      'the saved offset', (tester) async {
    // The top paragraph (index 98, para 99) shows its lower part; the next
    // one (para 100) starts inside the top band, so it is the stored id.
    await pumpReader(
      tester,
      const ReaderTabInfo(
        bookId: 'dn1',
        bookName: 'dn1',
        scrollOffset: 98 - 0.1,
        currentParaId: 100,
      ),
    );

    final top = drawn(tester).first;
    expect(top.index, 98, reason: 'the saved top paragraph is on top');
    expect(top.itemLeadingEdge, closeTo(-0.1, 0.004));
    expect(at(tester, 99).itemLeadingEdge, lessThanOrEqualTo(0.1025),
        reason: 'the fixture must have the reading paragraph inside the '
            'band, or it does not test the mismatch');

    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets(
      'after a jump to a heading, a tab switch and back keeps the heading '
      'the same number of pixels from the top', (tester) async {
    final container = await pumpReader(
      tester,
      const ReaderTabInfo(bookId: 'dn1', bookName: 'dn1', initialParaId: 105),
    );
    // The jump parks para 105 (index 104) a little under the top, with
    // para 104 peeking in above it.
    final heightBefore = listHeight(tester);
    final pixelsBefore = at(tester, 104).itemLeadingEdge * heightBefore;
    expect(drawn(tester).first.index, 103,
        reason: 'the fixture needs the paragraph above to peek in');
    expect(container.read(readerTabsProvider).activeTab!.currentParaId, 105);

    final tabs = container.read(readerTabsProvider.notifier);
    tabs.openTab(const ReaderTabInfo(bookId: 'dn2', bookName: 'dn2'));
    await tester.pumpAndSettle();
    tabs.switchTo(0);
    await tester.pumpAndSettle();

    expect(container.read(readerTabsProvider).activeTab!.bookId, 'dn1');
    // The second tab put the tab strip above the list, so the list is
    // shorter now. A saved fraction of the old height is then another number
    // of pixels, which this test would miss if it compared fractions.
    final heightAfter = listHeight(tester);
    expect(heightAfter, lessThan(heightBefore),
        reason: 'the fixture needs the list to change height');
    expect(at(tester, 104).itemLeadingEdge * heightAfter,
        closeTo(pixelsBefore, 1.0),
        reason: 'the heading must come back the same distance from the top');

    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets(
      'deep inside a paragraph taller than the list, a tab switch and back '
      'keeps the place', (tester) async {
    final container = await pumpReader(
      tester,
      const ReaderTabInfo(bookId: 'dn1', bookName: 'dn1', initialParaId: 50),
    );
    await tester.pump(const Duration(seconds: 4));
    await tester.dragFrom(const Offset(210, 500), const Offset(0, -900));
    await tester.pumpAndSettle();
    // Past the position throttle, so the place is stored.
    await tester.pump(const Duration(seconds: 2));

    final heightBefore = listHeight(tester);
    final top = drawn(tester).first;
    expect(top.index, 49, reason: 'para 50 is on top');
    expect(top.itemLeadingEdge, lessThan(-1),
        reason: 'the fixture must be read more than one list height into '
            'the paragraph, or it does not test the decode');
    final pixelsBefore = top.itemLeadingEdge * heightBefore;

    final tabs = container.read(readerTabsProvider.notifier);
    tabs.openTab(const ReaderTabInfo(bookId: 'dn2', bookName: 'dn2'));
    await tester.pumpAndSettle();
    tabs.switchTo(0);
    await tester.pumpAndSettle();

    final after = drawn(tester).first;
    expect(after.index, 49, reason: 'the same paragraph must be on top');
    expect(after.itemLeadingEdge * listHeight(tester),
        closeTo(pixelsBefore, 1.0),
        reason: 'the place inside the paragraph must come back');

    await tester.pump(const Duration(seconds: 4));
  });
}
