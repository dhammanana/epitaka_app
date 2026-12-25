/// A search result paragraph can show several matching lines. Tapping one of
/// those lines must open the reader at that line, not at the paragraph's
/// first match. The outer paragraph tap still opens the first match.
library;

import 'package:epitaka/core/database/app_database.dart';
import 'package:epitaka/core/models/app_models.dart';
import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/features/reader/providers/reader_tabs_provider.dart';
import 'package:epitaka/features/search/providers/search_provider.dart';
import 'package:epitaka/features/search/widgets/search_panel.dart';
import 'package:epitaka/features/search/widgets/search_results_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FixedSearchNotifier extends SearchNotifier {
  _FixedSearchNotifier(super.ref, SearchResults results) {
    state = results;
  }

  @override
  Future<void> ensureIndexBuilt() async {}

  @override
  Future<List<SearchSuggestion>> getSuggestions(String prefix) async => [];
}

const _firstLine = SearchResultLine(
  lineId: 11,
  pali: 'first dhamma line',
  isMatch: true,
);

const _secondLine = SearchResultLine(
  lineId: 22,
  pali: 'second dhamma line',
  isMatch: true,
);

const _item = SearchResultItem(
  bookId: 'b1',
  paraId: 636,
  lines: [_firstLine, _secondLine],
);

SearchResults _results() => SearchResults(
  query: 'dhamma',
  totalResults: 1,
  bookSummaries: [
    BookResultSummary(
      book: const BookInfo(id: 1, bookId: 'b1', bookName: 'Book One'),
      totalCount: 1,
      isExpanded: true,
      loadedPages: const [
        [_item],
      ],
    ),
  ],
);

List<Override> _overrides(SearchResults results) => [
  settingsProvider.overrideWith((ref) {
    final notifier = SettingsNotifier(null);
    notifier.state = const AppSettings(showTranslation: false);
    return notifier;
  }),
  searchProvider.overrideWith((ref) => _FixedSearchNotifier(ref, results)),
];

Widget _app(Widget child) => MaterialApp(
  supportedLocales: AppLocalizationsDelegate.supportedLocales,
  localizationsDelegates: const [
    AppLocalizationsDelegate(),
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: Scaffold(body: child),
);

Future<ProviderContainer> _pumpWithContainer(
  WidgetTester tester,
  Widget child,
) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  final results = _results();
  final container = ProviderContainer(overrides: _overrides(results));
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: _app(child)),
  );
  await tester.pump();
  return container;
}

Finder _lineText(String text) => find.textContaining(text, findRichText: true);

void main() {
  testWidgets('SearchResultItemView reports tapped line and keeps row tap', (
    tester,
  ) async {
    final results = _results();
    final pageTaps = <int>[];
    final lineTaps = <SearchResultLine>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(results),
        child: _app(
          Builder(
            builder: (context) => SearchResultItemView(
              item: _item,
              colors: Theme.of(context).colorScheme,
              query: 'dhamma',
              onTap: () => pageTaps.add(_item.paraId),
              onLineTap: lineTaps.add,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(_lineText('second dhamma line'));
    await tester.pump();
    expect(lineTaps.map((line) => line.lineId), [22]);
    expect(pageTaps, isEmpty);

    await tester.tap(find.text('§636'));
    await tester.pump();
    expect(pageTaps, [636]);
    expect(lineTaps.length, 1);
  });

  testWidgets('SearchResultsView opens the reader at the clicked line', (
    tester,
  ) async {
    final container = await _pumpWithContainer(
      tester,
      SearchResultsView(state: _results()),
    );
    await tester.tap(_lineText('second dhamma line'));
    await tester.pump();

    final tab = container.read(readerTabsProvider).activeTab;
    expect(tab?.bookId, 'b1');
    expect(tab?.initialParaId, 636);
    expect(tab?.initialLineId, 22);
  });

  testWidgets('SearchPanel opens the reader at the clicked line', (
    tester,
  ) async {
    final container = await _pumpWithContainer(tester, const SearchPanel());
    await tester.pump();

    await tester.tap(_lineText('second dhamma line'));
    await tester.pump();

    final tab = container.read(readerTabsProvider).activeTab;
    expect(tab?.bookId, 'b1');
    expect(tab?.initialParaId, 636);
    expect(tab?.initialLineId, 22);
  });
}
