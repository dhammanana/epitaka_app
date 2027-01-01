/// A copied passage cites the page it starts on.
///
/// The database marks a page only on the line where the page starts, so most
/// passages carry no mark of their own.
///
/// Real rows: MN 10's opening, M-i paragraphs 275 to 284, from epitaka.db.
library;

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:epitaka/core/database/app_database.dart';
import 'package:epitaka/core/database/epitaka_database.dart';
import 'package:epitaka/core/providers/app_db_provider.dart';
import 'package:epitaka/core/providers/database_provider.dart';
import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/features/reader/providers/reader_tabs_provider.dart';
import 'package:epitaka/features/reader/providers/reader_provider.dart';
import 'package:epitaka/features/reader/services/section_copy_service.dart';
import 'package:epitaka/router/app_router.dart';
import 'package:epitaka/shared/utils/copy_types.dart';

final _fixture =
    jsonDecode(File('test/fixtures/mn10_page_rows.json').readAsStringSync())
        as Map<String, dynamic>;

const _template = 'PTS p.{pts_page} VRI p.{vri_page} Thai p.{thai_page}';

Future<EpitakaDatabase> _seedMn10() async {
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
  await db
      .into(db.books)
      .insert(
        BooksCompanion.insert(bookId: 'M-i', bookName: const Value('M-i')),
      );
  await db.batch((b) {
    for (final r in _fixture['sentences'] as List) {
      final row = r as List;
      b.insert(
        db.sentences,
        SentencesCompanion.insert(
          bookId: 'M-i',
          paraId: row[0] as int,
          lineId: row[1] as int,
          pali: Value(row[2] as String),
          vripage: Value(row[3] as String?),
          ptspage: Value(row[4] as String?),
          thaipage: Value(row[5] as String?),
          mypage: Value(row[6] as String?),
        ),
      );
    }
  });
  for (final h in _fixture['headings'] as List) {
    await db.customStatement(
      'INSERT INTO headings (book_id, para_id, level, title) '
      'VALUES (?, ?, ?, ?)',
      ['M-i', h[0], h[1], h[2]],
    );
  }
  return db;
}

Future<void> _pumpFrames(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

typedef _App = ({
  WidgetRef ref,
  ProviderContainer container,
  String? Function() copied,
});

Future<_App> _openMn10(WidgetTester tester) async {
  final pali = await _seedMn10();
  final appDb = AppDatabase(NativeDatabase.memory());
  addTearDown(() async {
    await pali.close();
    await appDb.close();
  });
  final container = ProviderContainer(
    overrides: [
      epitakaDbProvider.overrideWith((ref) async => pali),
      appDbProvider.overrideWith((ref) async => appDb),
      settingsProvider.overrideWith((ref) {
        final notifier = SettingsNotifier(null);
        // No translation: the reader joins each paragraph's Pāḷi into one
        // block, the mode in which Copy measures line edges.
        notifier.state = const AppSettings(
          showTranslation: false,
          copyIncludeLink: false,
          enabledTranslations: [],
          quoteTemplate: _template,
        );
        return notifier;
      }),
    ],
  );
  addTearDown(container.dispose);

  tester.view.physicalSize = const Size(1400, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  String? copied;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('net.cubiclab.clipboard/methods'),
    (call) async {
      if (call.method == 'copyRichText') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return true;
    },
  );
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    },
  );

  WidgetRef? capturedRef;
  final router = buildRouter();
  router.go('/reader');
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: Consumer(
        builder: (context, ref, child) {
          capturedRef = ref;
          return child!;
        },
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
  );
  await tester.pumpAndSettle();

  container
      .read(readerTabsProvider.notifier)
      .openTab(
        const ReaderTabInfo(bookId: 'M-i', bookName: 'M-i', initialParaId: 281),
      );
  await _pumpFrames(tester, 40);

  return (ref: capturedRef!, container: container, copied: () => copied);
}

void main() {
  testWidgets('Copy section cites the page its text starts on', (tester) async {
    final app = await _openMn10(tester);
    final ctx = tester.element(find.byType(Scaffold).first);
    await tester.runAsync(() async {
      await SectionCopyService.copySection(
        ref: app.ref,
        context: ctx,
        bookId: 'M-i',
        heading: const ParagraphHeading(
          title: '10. Mahāsatipaṭṭhānasuttaṃ',
          level: 4,
          paraId: 280,
        ),
        scope: CopyScope.pali,
        withCommentaries: false,
      );
    });
    await _pumpFrames(tester, 40);

    // Thai and VRI are marked on the first text line, PTS last on para 275.
    expect(app.copied(), contains('PTS p.1.55 VRI p.1.71 Thai p.1.103'));
  });
}
