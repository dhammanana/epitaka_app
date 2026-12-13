// Widget tests for the mobile reader header's canon search shortcut:
// placement to the left of Go to sutta, conditional rendering, and real
// ReaderScreen navigation to /search.
library;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:epitaka/core/database/app_database.dart';
import 'package:epitaka/core/database/epitaka_database.dart';
import 'package:epitaka/core/providers/app_db_provider.dart';
import 'package:epitaka/core/providers/database_provider.dart';
import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/features/reader/providers/reader_tabs_provider.dart';
import 'package:epitaka/features/reader/screens/reader_screen.dart';
import 'package:epitaka/features/reader/widgets/reader_app_bar.dart';
import 'package:epitaka/shared/widgets/responsive_scaffold.dart';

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

  await db.into(db.books).insert(
        BooksCompanion.insert(
          bookId: 'dn1',
          bookName: const Value('Dīgha Nikāya 1'),
        ),
      );
  await db.into(db.sentences).insert(
        SentencesCompanion.insert(
          bookId: 'dn1',
          paraId: 1,
          lineId: 1,
          pali: const Value('Evaṃ me sutaṃ.'),
        ),
      );

  return db;
}

void main() {
  group('ReaderAppBar search shortcut', () {
    Widget wrap(Widget child) {
      return ProviderScope(
        child: MaterialApp(
          supportedLocales: AppLocalizationsDelegate.supportedLocales,
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(body: child),
        ),
      );
    }

    testWidgets('places search icon to the left of Go to sutta and invokes '
        'callback on tap', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var searchTapped = 0;
      var goToTapped = 0;

      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => ReaderAppBar(
              bookId: 'dn1',
              bookName: 'Dīgha Nikāya — Sīlakkhandhavaggapāḷi',
              colors: Theme.of(context).colorScheme,
              showCollapsed: false,
              onSearchTap: () => searchTapped++,
              onGoToSuttaTap: () => goToTapped++,
              onSettingsTap: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final searchIcon = find.byIcon(Icons.search);
      final goToIcon = find.byIcon(Icons.near_me_outlined);
      final settingsIcon = find.byIcon(Icons.settings);

      expect(searchIcon, findsOneWidget);
      expect(goToIcon, findsOneWidget);
      expect(settingsIcon, findsOneWidget);

      final searchX = tester.getCenter(searchIcon).dx;
      final goToX = tester.getCenter(goToIcon).dx;
      final settingsX = tester.getCenter(settingsIcon).dx;

      expect(searchX, lessThan(goToX));
      expect(goToX, lessThan(settingsX));

      final searchButton = tester.widget<IconButton>(
        find.ancestor(of: searchIcon, matching: find.byType(IconButton)),
      );
      expect(searchButton.tooltip, 'Search');

      await tester.tap(searchIcon);
      await tester.pump();
      expect(searchTapped, 1);
      expect(goToTapped, 0);
    });

    testWidgets('omits search icon when onSearchTap is null or custom actions '
        'are supplied', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => ReaderAppBar(
              bookId: 'dn1',
              bookName: 'Dīgha Nikāya 1',
              colors: Theme.of(context).colorScheme,
              showCollapsed: false,
              onGoToSuttaTap: () {},
              onSettingsTap: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.search), findsNothing);

      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => ReaderAppBar(
              bookId: 'dn1',
              bookName: 'Dīgha Nikāya 1',
              colors: Theme.of(context).colorScheme,
              showCollapsed: false,
              onSearchTap: () {},
              onGoToSuttaTap: () {},
              onSettingsTap: () {},
              actions: const [Icon(Icons.star)],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.search), findsNothing);
      expect(find.byIcon(Icons.star), findsOneWidget);
    });
  });

  group('ReaderScreen mobile header search wiring', () {
    late EpitakaDatabase db;
    late AppDatabase appDb;

    setUp(() async {
      db = await _seedDatabase();
      appDb = AppDatabase(NativeDatabase.memory());
    });

    tearDown(() async {
      await appDb.close();
      await db.close();
    });

    testWidgets('tapping the header search icon on mobile pushes /search and '
        'back returns to the reader', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(
        overrides: [
          appDbProvider.overrideWith((ref) async => appDb),
          epitakaDbProvider.overrideWith((ref) async => db),
          settingsProvider.overrideWith((ref) {
            final notifier = SettingsNotifier(null);
            notifier.state = const AppSettings(showTranslation: false);
            return notifier;
          }),
        ],
      );
      addTearDown(container.dispose);

      final router = GoRouter(
        initialLocation: '/reader',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('library-screen')),
          ),
          GoRoute(
            path: '/reader',
            builder: (_, _) => const ResponsiveScaffold(child: ReaderScreen()),
          ),
          GoRoute(
            path: '/search',
            builder: (context, _) => Scaffold(
              appBar: AppBar(
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => context.pop(),
                ),
              ),
              body: const Text('canon-search-screen'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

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

      container.read(readerTabsProvider.notifier).openTab(
            const ReaderTabInfo(bookId: 'dn1', bookName: 'Dīgha Nikāya 1'),
          );
      for (var i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      final appBar = find.byType(ReaderAppBar);
      expect(appBar, findsOneWidget);

      final searchIcon = find.descendant(
        of: appBar,
        matching: find.byIcon(Icons.search),
      );
      final goToIcon = find.descendant(
        of: appBar,
        matching: find.byIcon(Icons.near_me_outlined),
      );
      expect(searchIcon, findsOneWidget);
      expect(goToIcon, findsOneWidget);
      expect(
        tester.getCenter(searchIcon).dx,
        lessThan(tester.getCenter(goToIcon).dx),
      );

      await tester.tap(searchIcon);
      await tester.pumpAndSettle();

      expect(find.text('canon-search-screen'), findsOneWidget);
      final stack = router.routerDelegate.currentConfiguration.matches
          .map((m) => m.matchedLocation)
          .toList();
      expect(stack, ['/reader', '/search']);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(find.text('canon-search-screen'), findsNothing);
      expect(find.byType(ReaderAppBar), findsOneWidget);
    });
  });
}
