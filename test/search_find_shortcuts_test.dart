/// Regression: pressing the canon search (Ctrl+Shift+F) or in-book find
/// (Ctrl+F) shortcut while the search UI is already open must never close it.
/// Instead, it keeps the UI open, focuses the input field, and highlights all
/// existing text so Enter searches again and typing replaces it.
library;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:epitaka/core/database/app_database.dart' hide SearchResultRow;
import 'package:epitaka/core/database/epitaka_database.dart';
import 'package:epitaka/core/providers/app_db_provider.dart';
import 'package:epitaka/core/providers/database_provider.dart';
import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/features/reader/providers/reader_search_notifier.dart';
import 'package:epitaka/features/reader/providers/reader_tabs_provider.dart';
import 'package:epitaka/features/reader/screens/reader_screen.dart';
import 'package:epitaka/features/reader/widgets/reader_in_book_search_bar.dart';
import 'package:epitaka/features/search/providers/search_provider.dart';
import 'package:epitaka/features/search/widgets/search_panel.dart';
import 'package:epitaka/features/search/widgets/search_screen.dart';
import 'package:epitaka/router/app_router.dart';
import 'package:epitaka/shared/providers/side_panel_provider.dart';
import 'package:epitaka/shared/utils/app_shortcuts.dart';

class _SpySearchNotifier extends SearchNotifier {
  _SpySearchNotifier(super.ref);

  final List<String> searchCalls = [];

  @override
  Future<void> ensureIndexBuilt() async {}

  @override
  Future<List<SearchSuggestion>> getSuggestions(String prefix) async => [];

  @override
  Future<void> search({
    required String query,
    int distance = 0,
    bool regex = false,
  }) async {
    searchCalls.add(query);
  }
}

Future<EpitakaDatabase> _seedBookDb() async {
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

  await db.into(db.books).insert(
    BooksCompanion.insert(
      bookId: 'dn1',
      bookName: const Value('Dīgha Nikāya 1'),
    ),
  );

  for (var i = 1; i <= 10; i++) {
    final text = (i == 3 || i == 7)
        ? 'evaṃ me sutaṃ dhamma paragraph $i'
        : 'evaṃ me sutaṃ buddha paragraph $i';
    await db.into(db.sentences).insert(
      SentencesCompanion.insert(
        bookId: 'dn1',
        paraId: i,
        lineId: 1,
        pali: Value(text),
      ),
    );
  }

  return db;
}

Future<void> _sendCtrlShiftF(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
  await tester.pump();
}

Future<void> _sendCtrlF(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.keyF);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.keyF);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
  await tester.pump();
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() done, {
  Duration limit = const Duration(seconds: 5),
}) async {
  const step = Duration(milliseconds: 100);
  for (var t = Duration.zero; !done() && t < limit; t += step) {
    await tester.pump(step);
  }
}

void main() {
  setUp(() {
    AppShortcuts.overrides = const {};
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    AppShortcuts.overrides = const {};
  });

  testWidgets(
    'Ctrl+Shift+F on desktop keeps SearchPanel open, focuses it, and selects all text',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      late _SpySearchNotifier spy;
      final navKey = GlobalKey<NavigatorState>();
      final outsideFocus = FocusNode();
      addTearDown(outsideFocus.dispose);

      final container = ProviderContainer(
        overrides: [
          searchProvider.overrideWith((ref) => spy = _SpySearchNotifier(ref)),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (context, ref, _) {
              final panels = ref.watch(sidePanelProvider);
              return CallbackShortcuts(
                bindings: AppShortcuts.bindings(navKey, ref),
                child: MaterialApp(
                  navigatorKey: navKey,
                  supportedLocales: AppLocalizationsDelegate.supportedLocales,
                  localizationsDelegates: const [
                    AppLocalizationsDelegate(),
                    GlobalMaterialLocalizations.delegate,
                    GlobalWidgetsLocalizations.delegate,
                    GlobalCupertinoLocalizations.delegate,
                  ],
                  home: Scaffold(
                    body: Row(
                      children: [
                        if (panels.left.openPanel == SidePanelType.search)
                          SizedBox(
                            width: 340,
                            child: SearchPanel(
                              autoFocus: panels.left.autoFocus,
                            ),
                          ),
                        Expanded(
                          child: Focus(
                            focusNode: outsideFocus,
                            autofocus: true,
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pump();

      // 1. Open SearchPanel with Ctrl+Shift+F.
      await _sendCtrlShiftF(tester);
      expect(
        container.read(sidePanelProvider).left.openPanel,
        SidePanelType.search,
      );
      expect(find.byType(SearchPanel), findsOneWidget);

      final fieldFinder = find.descendant(
        of: find.byType(SearchPanel),
        matching: find.byType(TextField),
      );
      TextField field() => tester.widget<TextField>(fieldFinder);
      expect(field().focusNode!.hasPrimaryFocus, isTrue);

      // 2. Type query and submit via Enter.
      await tester.enterText(fieldFinder, 'dhamma');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump(const Duration(milliseconds: 150));
      expect(spy.searchCalls, ['dhamma']);

      // 3. Move focus away and collapse selection.
      outsideFocus.requestFocus();
      field().controller!.selection = const TextSelection.collapsed(offset: 2);
      await tester.pump();
      expect(field().focusNode!.hasPrimaryFocus, isFalse);

      // 4. Press Ctrl+Shift+F again: stays open, focuses field, selects all.
      await _sendCtrlShiftF(tester);
      expect(
        container.read(sidePanelProvider).left.openPanel,
        SidePanelType.search,
      );
      expect(find.byType(SearchPanel), findsOneWidget);
      expect(field().focusNode!.hasPrimaryFocus, isTrue);
      expect(
        field().controller!.selection,
        const TextSelection(baseOffset: 0, extentOffset: 6),
      );

      // Pressing Enter runs the search again for the highlighted text.
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(spy.searchCalls, ['dhamma', 'dhamma']);

      // 5. While already focused with collapsed cursor, Ctrl+Shift+F still
      // stays open and highlights all text.
      field().controller!.selection = const TextSelection.collapsed(offset: 6);
      await tester.pump();
      await _sendCtrlShiftF(tester);
      expect(
        container.read(sidePanelProvider).left.openPanel,
        SidePanelType.search,
      );
      expect(field().focusNode!.hasPrimaryFocus, isTrue);
      expect(
        field().controller!.selection,
        const TextSelection(baseOffset: 0, extentOffset: 6),
      );

      // 6. Toggling via the sidebar icon still closes SearchPanel.
      container.read(sidePanelProvider.notifier).toggle(SidePanelType.search);
      await tester.pump();
      expect(container.read(sidePanelProvider).left.openPanel, isNull);
    },
  );

  testWidgets(
    'Ctrl+Shift+F on narrow layout keeps SearchScreen open without stacking a duplicate, focuses it, and selects all text',
    (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      late _SpySearchNotifier spy;
      final navKey = GlobalKey<NavigatorState>();
      final outsideFocus = FocusNode();
      addTearDown(outsideFocus.dispose);

      final container = ProviderContainer(
        overrides: [
          searchProvider.overrideWith((ref) => spy = _SpySearchNotifier(ref)),
        ],
      );
      addTearDown(container.dispose);

      final router = GoRouter(
        navigatorKey: navKey,
        routes: [
          GoRoute(
            path: AppRoutes.library,
            builder: (_, _) => Scaffold(
              body: Focus(
                focusNode: outsideFocus,
                autofocus: true,
                child: const Text('home'),
              ),
            ),
          ),
          GoRoute(
            path: AppRoutes.search,
            builder: (_, _) => const SearchScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (context, ref, _) => CallbackShortcuts(
              bindings: AppShortcuts.bindings(navKey, ref),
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
          ),
        ),
      );
      await tester.pumpAndSettle();

      int depth() => router.routerDelegate.currentConfiguration.matches.length;

      // 1. Open SearchScreen with Ctrl+Shift+F.
      await _sendCtrlShiftF(tester);
      await tester.pumpAndSettle();
      expect(depth(), 2);
      expect(find.byType(SearchScreen), findsOneWidget);

      final fieldFinder = find.descendant(
        of: find.byType(SearchScreen),
        matching: find.byType(TextField),
      );
      TextField field() => tester.widget<TextField>(fieldFinder);
      expect(field().focusNode!.hasPrimaryFocus, isTrue);

      // 2. Type query and submit.
      await tester.enterText(fieldFinder, 'dhamma');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump(const Duration(milliseconds: 150));
      expect(spy.searchCalls, ['dhamma']);

      // 3. Unfocus field and collapse selection.
      field().focusNode!.unfocus();
      field().controller!.selection = const TextSelection.collapsed(offset: 1);
      await tester.pump();
      expect(field().focusNode!.hasPrimaryFocus, isFalse);

      // 4. Press Ctrl+Shift+F again: no duplicate route, focuses and selects all.
      await _sendCtrlShiftF(tester);
      await tester.pumpAndSettle();
      expect(depth(), 2);
      expect(field().focusNode!.hasPrimaryFocus, isTrue);
      expect(
        field().controller!.selection,
        const TextSelection(baseOffset: 0, extentOffset: 6),
      );

      // Pressing Enter runs search again for current text.
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(spy.searchCalls, ['dhamma', 'dhamma']);

      // Drawer-opened search (/search?fromDrawer=true) also stays at depth 1.
      router.go('/search?fromDrawer=true');
      await tester.pumpAndSettle();
      expect(depth(), 1);
      await _sendCtrlShiftF(tester);
      await tester.pumpAndSettle();
      expect(depth(), 1);
    },
  );

  testWidgets(
    'Ctrl+Shift+F focuses visible SearchScreen when mounted over a desktop SearchPanel',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final navKey = GlobalKey<NavigatorState>();
      final container = ProviderContainer(
        overrides: [
          searchProvider.overrideWith((ref) => _SpySearchNotifier(ref)),
        ],
      );
      addTearDown(container.dispose);

      final router = GoRouter(
        navigatorKey: navKey,
        routes: [
          GoRoute(
            path: AppRoutes.library,
            builder: (_, _) => const Scaffold(
              body: SizedBox(width: 340, child: SearchPanel()),
            ),
          ),
          GoRoute(
            path: AppRoutes.search,
            builder: (_, _) => const SearchScreen(),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (context, ref, _) => CallbackShortcuts(
              bindings: AppShortcuts.bindings(navKey, ref),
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
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open SearchPanel underneath, then push full-page SearchScreen on top.
      container
          .read(sidePanelProvider.notifier)
          .open(SidePanelType.search, autoFocus: false);
      router.push(AppRoutes.search);
      await tester.pumpAndSettle();

      final screenFieldFinder = find.descendant(
        of: find.byType(SearchScreen),
        matching: find.byType(TextField),
      );
      await tester.enterText(screenFieldFinder, 'dhamma');
      final screenField = tester.widget<TextField>(screenFieldFinder);
      screenField.focusNode!.unfocus();
      screenField.controller!.selection = const TextSelection.collapsed(
        offset: 2,
      );
      await tester.pump();

      await _sendCtrlShiftF(tester);
      await tester.pumpAndSettle();

      expect(screenField.focusNode!.hasPrimaryFocus, isTrue);
      expect(
        screenField.controller!.selection,
        const TextSelection(baseOffset: 0, extentOffset: 6),
      );
    },
  );

  testWidgets(
    'Ctrl+F in reader keeps in-book find bar open, focuses it, and selects all text',
    (tester) async {
      final db = await _seedBookDb();
      addTearDown(db.close);
      // The reader watches the annotation list, which would otherwise open the
      // real app_data.db of the machine running the test.
      final appDb = AppDatabase(NativeDatabase.memory());
      addTearDown(appDb.close);

      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final navKey = GlobalKey<NavigatorState>();
      final outsideFocus = FocusNode();
      addTearDown(outsideFocus.dispose);

      final container = ProviderContainer(
        overrides: [
          epitakaDbProvider.overrideWith((ref) async => db),
          appDbProvider.overrideWith((ref) async => appDb),
          settingsProvider.overrideWith((ref) {
            final notifier = SettingsNotifier(null);
            notifier.state = const AppSettings(showTranslation: false);
            return notifier;
          }),
        ],
      );
      addTearDown(container.dispose);

      final router = GoRouter(
        navigatorKey: navKey,
        initialLocation: AppRoutes.reader,
        routes: [
          GoRoute(
            path: AppRoutes.reader,
            builder: (_, _) => Focus(
              focusNode: outsideFocus,
              autofocus: true,
              child: const ReaderScreen(),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (context, ref, _) => CallbackShortcuts(
              bindings: AppShortcuts.bindings(navKey, ref),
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
          ),
        ),
      );
      await tester.pumpAndSettle();

      container.read(readerTabsProvider.notifier).openTab(
        const ReaderTabInfo(bookId: 'dn1', bookName: 'Dīgha Nikāya 1'),
      );
      await _pumpUntil(
        tester,
        () => find
            .textContaining('paragraph 1', findRichText: true)
            .evaluate()
            .isNotEmpty,
      );

      // 1. Open in-book find bar with Ctrl+F.
      await _sendCtrlF(tester);
      expect(container.read(inBookSearchProvider).showSearchBar, isTrue);
      expect(find.byType(ReaderInBookSearchBar), findsOneWidget);

      final notifier = container.read(inBookSearchProvider.notifier);
      expect(notifier.searchFocusNode.hasPrimaryFocus, isTrue);

      // 2. Enter query and wait for matches.
      final fieldFinder = find.descendant(
        of: find.byType(ReaderInBookSearchBar),
        matching: find.byType(TextField),
      );
      await tester.enterText(fieldFinder, 'dhamma');
      await _pumpUntil(
        tester,
        () => container.read(inBookSearchProvider).matchCount == 2,
      );
      expect(container.read(inBookSearchProvider).matchIndex, 0);

      // 3. Move focus away and collapse selection.
      outsideFocus.requestFocus();
      notifier.searchController.selection = const TextSelection.collapsed(
        offset: 2,
      );
      await tester.pump();
      expect(notifier.searchFocusNode.hasPrimaryFocus, isFalse);

      // 4. Press Ctrl+F again: stays open, focuses field, selects all.
      await _sendCtrlF(tester);
      expect(container.read(inBookSearchProvider).showSearchBar, isTrue);
      expect(find.byType(ReaderInBookSearchBar), findsOneWidget);
      expect(notifier.searchFocusNode.hasPrimaryFocus, isTrue);
      expect(
        notifier.searchController.selection,
        const TextSelection(baseOffset: 0, extentOffset: 6),
      );

      // Pressing Enter steps to the next match.
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(container.read(inBookSearchProvider).matchIndex, 1);

      // 5. While already focused with collapsed cursor, Ctrl+F still stays
      // open and highlights all text.
      notifier.searchController.selection = const TextSelection.collapsed(
        offset: 6,
      );
      await tester.pump();
      await _sendCtrlF(tester);
      expect(container.read(inBookSearchProvider).showSearchBar, isTrue);
      expect(notifier.searchFocusNode.hasPrimaryFocus, isTrue);
      expect(
        notifier.searchController.selection,
        const TextSelection(baseOffset: 0, extentOffset: 6),
      );

      // 6. Close button still closes the find bar.
      await tester.tap(
        find.descendant(
          of: find.byType(ReaderInBookSearchBar),
          matching: find.byIcon(Icons.close),
        ),
      );
      await tester.pump();
      expect(container.read(inBookSearchProvider).showSearchBar, isFalse);

      // Let any jump highlight timers finish before teardown.
      for (var i = 0; i < 35; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    },
  );
}
