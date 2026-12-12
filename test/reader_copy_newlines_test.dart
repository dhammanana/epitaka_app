/// Copying a passage selected across several lines must keep its line breaks.
///
/// The reader draws each Pāli line (or each joined block of a paragraph) as
/// its own selectable widget, and Flutter's SelectionArea concatenates the
/// selected widgets' text with NO separator. Copy therefore has to rebuild the
/// lines from the book data; when that matching failed, Copy fell back to the
/// concatenated selection and the passage was pasted as one long line.
///
/// Level-10 rows are inline section markers ("1.[Ka] …"): the reader draws
/// their text as part of the body and no heading block, so Copy must not
/// insert a heading segment for them. Doing so shifted the concatenated text
/// and made every selection crossing the marker fall back to one line.
///
/// Real rows: Peṭakopadesa 630–642, with a level-1 heading at 633 and a
/// level-10 marker at 636.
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

import 'package:epitaka/core/database/epitaka_database.dart';
import 'package:epitaka/core/database/translation_database.dart';
import 'package:epitaka/core/providers/database_provider.dart';
import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/features/reader/providers/reader_selection_notifier.dart';
import 'package:epitaka/features/reader/providers/reader_tabs_provider.dart';
import 'package:epitaka/features/reader/services/reader_copy_service.dart';
import 'package:epitaka/router/app_router.dart';
import 'package:epitaka/shared/utils/copy_types.dart';

final _petRows = [
  for (final r
      in jsonDecode(File('test/fixtures/pet_636_rows.json').readAsStringSync())
          as List)
    (r as List).cast<Object?>(),
];

Future<EpitakaDatabase> _seedPali() async {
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
        BooksCompanion.insert(bookId: 'Pet', bookName: const Value('Pet')),
      );
  for (final r in _petRows) {
    await db
        .into(db.sentences)
        .insert(
          SentencesCompanion.insert(
            bookId: 'Pet',
            paraId: r[0] as int,
            lineId: r[1] as int,
            pali: Value(r[2] as String),
          ),
        );
  }
  await db.customStatement(
    'INSERT INTO headings (book_id, para_id, level, title) VALUES (?, ?, ?, ?)',
    ['Pet', 633, 1, '4. Suttavicayacatutthabhūmi'],
  );
  await db.customStatement(
    'INSERT INTO headings (book_id, para_id, level, title) VALUES (?, ?, ?, ?)',
    ['Pet', 636, 10, 'Ka'],
  );
  return db;
}

Future<TranslationDatabase> _seedEnglish() async {
  final db = TranslationDatabase(NativeDatabase.memory());
  for (final r in _petRows) {
    await db.customStatement(
      'INSERT INTO sentences (book_id, para_id, line_id, translation) '
      'VALUES (?, ?, ?, ?)',
      ['Pet', r[0], r[1], r[3]],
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
  for (final showHeadings in [true, false]) {
    for (final mode in [
      TranslationDisplayMode.sideBySide,
      TranslationDisplayMode.lineByLine,
    ]) {
      final label = '${showHeadings ? 'headings' : 'no headings'} ${mode.name}';
      testWidgets('a long copy keeps its line breaks ($label)', (tester) async {
        final pali = await _seedPali();
        final english = await _seedEnglish();
        addTearDown(() async {
          await pali.close();
          await english.close();
        });
        final container = ProviderContainer(
          overrides: [
            epitakaDbProvider.overrideWith((ref) async => pali),
            translationDbProvider.overrideWith(
              (ref, code) async => code == 'en' ? english : null,
            ),
            settingsProvider.overrideWith((ref) {
              final notifier = SettingsNotifier(null);
              notifier.state = AppSettings(
                showPali: true,
                showTranslation: true,
                showHeadings: showHeadings,
                translationDisplayMode: mode,
                enabledTranslations: const ['en'],
                copyIncludeLink: false,
              );
              return notifier;
            }),
          ],
        );
        addTearDown(container.dispose);

        tester.view.physicalSize = const Size(1400, 3200);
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
                bookId: 'Pet',
                bookName: 'Pet',
                initialParaId: 630,
              ),
            );
        await _pumpFrames(tester, 40);

        // Para 630 line 1 -> para 636 line 21: crosses the level-1 heading at
        // 633 and the level-10 marker at 636.
        final start = _wordCenter(tester, 'Iti therassa');
        final end = _wordCenter(tester, 'upaparikkhitabbaṃ');
        final gesture = await tester.startGesture(start);
        await tester.pump(const Duration(milliseconds: 700));
        await gesture.moveTo(end);
        await tester.pump(const Duration(milliseconds: 200));
        await gesture.up();
        await _pumpFrames(tester, 5);

        final selection = container.read(readerSelectionProvider);
        final plainText = selection.lastSelectedContent?.plainText ?? '';
        expect(plainText, contains('therassa'), reason: 'the drag must select');

        final ctx = tester.element(find.byType(Scaffold).first);
        final settings = container.read(settingsProvider);
        await tester.runAsync(() async {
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
        });
        await _pumpFrames(tester, 5);

        expect(copied, isNotNull);
        final lines = copied!.split('\n');
        expect(
          lines.where((l) => l.trim().isNotEmpty).length,
          greaterThan(3),
          reason: 'a long copy must keep several lines, not one run of text',
        );
        expect(copied!.toLowerCase(), contains('upaparikkhitabbaṃ'));
      });
    }
  }
}
