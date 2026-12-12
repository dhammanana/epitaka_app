/// Copy in a book with very long paragraphs must finish at once.
///
/// In the joined display modes Copy splits each matched block back into its
/// lines by converting the block's text up to every line edge. Doing that for
/// every paragraph of the book, not only the selected ones, took 40 seconds
/// here on the Sīmavisodhanī, whose para 178 has 122 lines, and froze the
/// live app. Measured after the fix: under one second.
///
/// Real rows: the whole Sīmavisodhanī (Pāḷi and headings) from epitaka.db.
library;

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
import 'package:epitaka/features/reader/providers/reader_selection_notifier.dart';
import 'package:epitaka/features/reader/providers/reader_tabs_provider.dart';
import 'package:epitaka/features/reader/services/reader_copy_service.dart';
import 'package:epitaka/router/app_router.dart';
import 'package:epitaka/shared/utils/copy_types.dart';

final _fixture =
    jsonDecode(File('test/fixtures/simav_rows.json').readAsStringSync())
        as Map<String, dynamic>;

Future<EpitakaDatabase> _seedSimav() async {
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
        BooksCompanion.insert(bookId: 'Sīmav', bookName: const Value('Sīmav')),
      );
  await db.batch((b) {
    for (final r in _fixture['sentences'] as List) {
      final row = r as List;
      b.insert(
        db.sentences,
        SentencesCompanion.insert(
          bookId: 'Sīmav',
          paraId: row[0] as int,
          lineId: row[1] as int,
          pali: Value(row[2] as String),
        ),
      );
    }
  });
  for (final h in _fixture['headings'] as List) {
    await db.customStatement(
      'INSERT INTO headings (book_id, para_id, level, title) '
      'VALUES (?, ?, ?, ?)',
      ['Sīmav', h[0], h[1], h[2]],
    );
  }
  return db;
}

Future<void> _pumpFrames(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The middle of the first drawn [needle], in global coordinates.
Offset _wordCenter(WidgetTester tester, String needle) {
  for (final e in find.byType(RichText).evaluate()) {
    final rp = e.renderObject;
    if (rp is! RenderParagraph || !rp.attached || !rp.hasSize) continue;
    final i = rp.text.toPlainText().indexOf(needle);
    if (i < 0) continue;
    final box = rp
        .getBoxesForSelection(
          TextSelection(baseOffset: i, extentOffset: i + needle.length),
        )
        .first;
    return rp.localToGlobal(box.toRect().center);
  }
  throw StateError('"$needle" is not drawn');
}

void main() {
  testWidgets('a copy across three short paragraphs of the Sīmavisodhanī '
      'finishes at once and keeps its lines', (tester) async {
    final pali = await _seedSimav();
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
          const ReaderTabInfo(
            bookId: 'Sīmav',
            bookName: 'Sīmav',
            initialParaId: 5,
          ),
        );
    await _pumpFrames(tester, 40);

    // Para 5 "… vaṭṭaṃ …" to para 7 "… bhavane …".
    final start = _wordCenter(tester, 'vaṭṭaṃ');
    final end = _wordCenter(tester, 'bhavane');
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.moveTo(end);
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await _pumpFrames(tester, 5);

    final selection = container.read(readerSelectionProvider);
    final plainText = selection.lastSelectedContent?.plainText ?? '';
    expect(plainText, contains('nibbudaṃ'), reason: 'the drag must select');

    final ctx = tester.element(find.byType(Scaffold).first);
    final settings = container.read(settingsProvider);
    final watch = Stopwatch();
    await tester.runAsync(() async {
      watch.start();
      await ReaderCopyService.copySelectedContent(
        ref: capturedRef!,
        context: ctx,
        scope: CopyScope.both,
        addQuote: false,
        lastSelectedContent: selection.lastSelectedContent,
        visibleStartIndex: selection.visibleStartIndex,
        visibleEndIndex: selection.visibleEndIndex,
        script: settings.paliScript,
      );
      watch.stop();
    });
    await _pumpFrames(tester, 5);

    debugPrint('COPY_MS ${watch.elapsedMilliseconds}');
    expect(
      watch.elapsedMilliseconds,
      lessThan(10000),
      reason: 'Copy must not measure every paragraph of the book',
    );
    expect(copied, isNotNull);
    final lines = copied!
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .toList();
    expect(lines, hasLength(3), reason: 'one line per selected paragraph');
    expect(lines[1].toLowerCase(), contains('dhammavaraṃ namāma'));
  });
}
