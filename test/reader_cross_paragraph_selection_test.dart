/// Selecting across paragraphs in the joined display modes must highlight.
///
/// Side-by-side (and Pāli-only joined) draw a paragraph's lines as ONE Pāli
/// block and the converter that paints it is not compositional: Roman text of
/// more than one sentence is lower-cased as a whole (`Tattha … Kiṃnu …` →
/// `tattha … kiṃnu …`). The anchor builder converted each line and joined
/// the results, so the capitals it expected were never on screen and every
/// selection reaching a line start — anything spanning more than one
/// paragraph — resolved to no anchors. Real rows: Peṭakopadesa 630–642, where
/// para 634 (one line) is followed by the two-line para 635.
library;

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:epitaka/core/database/epitaka_database.dart';
import 'package:epitaka/core/database/translation_database.dart';
import 'package:epitaka/core/providers/database_provider.dart';
import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/features/annotations/services/selection_anchor_builder.dart';
import 'package:epitaka/features/reader/providers/reader_provider.dart';
import 'package:epitaka/features/reader/providers/reader_selection_notifier.dart';
import 'package:epitaka/features/reader/providers/reader_tabs_provider.dart';
import 'package:epitaka/router/app_router.dart';

final _petRows = [
  for (final r
      in jsonDecode(
            File('test/fixtures/pet_636_rows.json').readAsStringSync(),
          )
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
  for (final showPali in [true, false]) {
    for (final mode in [
      TranslationDisplayMode.sideBySide,
      TranslationDisplayMode.lineByLine,
    ]) {
      final label = '${showPali ? 'Pāli + English' : 'English'} ${mode.name}';
      testWidgets('a selection across paragraphs highlights ($label)', (
        tester,
      ) async {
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
                showPali: showPali,
                showTranslation: true,
                translationDisplayMode: mode,
                enabledTranslations: const ['en'],
              );
              return notifier;
            }),
          ],
        );
        addTearDown(container.dispose);

        tester.view.physicalSize = const Size(1400, 900);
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

        container.read(readerTabsProvider.notifier).openTab(
          const ReaderTabInfo(
            bookId: 'Pet',
            bookName: 'Pet',
            initialParaId: 630,
          ),
        );
        await _pumpFrames(tester, 40);

        // Para 634 line 1 -> para 635 line 1: two paragraphs apart.
        final start = _wordCenter(
          tester,
          showPali ? 'suttavicayo' : 'Threads',
        );
        final end = _wordCenter(
          tester,
          showPali ? 'upaparikkhiyati' : 'unwholesome states in terms',
        );
        final gesture = await tester.startGesture(start);
        await tester.pump(const Duration(milliseconds: 700));
        await gesture.moveTo(end);
        await tester.pump(const Duration(milliseconds: 200));
        await gesture.up();
        await _pumpFrames(tester, 5);

        final selection = container.read(readerSelectionProvider);
        final plainText = selection.lastSelectedContent?.plainText ?? '';
        // Exactly what AnnotationActions.resolveSelection passes.
        final settings = container.read(settingsProvider);
        final anchors = SelectionAnchorBuilder.buildAnchors(
          paragraphs: container.read(readerDataProvider('Pet')).paragraphs,
          plainText: plainText,
          script: settings.paliScript,
          enabledLangCodes: settings.visibleTranslationLangs.toSet(),
          visibleStartIndex: selection.visibleStartIndex,
          visibleEndIndex: selection.visibleEndIndex,
          displayMode: settings.translationDisplayMode,
          showPali: settings.showPali,
          showTranslation: settings.showTranslation,
          showHeadings: settings.showHeadings,
        );

        expect(
          plainText,
          contains(showPali ? 'suttavicayo' : 'Investigation of Threads'),
          reason: 'the drag must select text',
        );
        expect(
          anchors.map((a) => a.paraId).toSet(),
          containsAll(<int>[634, 635]),
          reason: 'the selection spans para 634 and 635',
        );
        if (showPali) {
          expect(anchors.where((a) => a.segment == 'pali'), isNotEmpty);
        } else {
          expect(anchors.where((a) => a.segment == 'translation'), isNotEmpty);
        }
      });
    }
  }
}
