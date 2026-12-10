/// Removing a highlight no longer requires the annotations screen: tapping
/// the marked text in the reader opens its action sheet (change color, edit
/// note, delete). A selection longer than one line is stored as several rows,
/// so the actions apply to the whole selection, not one fragment.
///
/// Real Peṭakopadesa rows (para 634 "40. Tattha katamo suttavicayo?" and para
/// 635's two lines), single-tap lookup mode, and the joined Pāli view where a
/// whole paragraph is one painted block.
library;

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:epitaka/core/database/app_database.dart';
import 'package:epitaka/core/database/epitaka_database.dart';
import 'package:epitaka/core/providers/app_db_provider.dart';
import 'package:epitaka/core/providers/database_provider.dart';
import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/features/annotations/models/annotation.dart';
import 'package:epitaka/features/annotations/services/annotation_repository.dart';
import 'package:epitaka/features/reader/providers/reader_tabs_provider.dart';
import 'package:epitaka/router/app_router.dart';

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

/// Text of every painted highlight run in the reader content.
List<String> _highlightedRuns(WidgetTester tester) {
  final runs = <String>[];
  for (final e in find.byType(RichText).evaluate()) {
    final richText = e.widget as RichText;
    richText.text.visitChildren((span) {
      if (span is TextSpan &&
          span.text != null &&
          span.style?.backgroundColor != null) {
        runs.add(span.text!);
      }
      return true;
    });
  }
  return runs;
}

/// A tap on [word] through SelectionArea's own tap pipeline (the same one the
/// reader's word lookup uses) — a clean tap the highlight layer acts on.
Future<void> _tapWord(WidgetTester tester, String word) async {
  final gesture = await tester.startGesture(_wordCenter(tester, word));
  await gesture.up();
  await tester.pumpAndSettle();
}

/// Open the real reader on Peṭakopadesa, seeding annotations first when
/// [seed] is given (so they are painted on the first frame).
Future<({ProviderContainer container, AppDatabase appDb})> _pumpReader(
  WidgetTester tester, {
  Future<void> Function(AnnotationRepository repo)? seed,
}) async {
  final pali = await _seedPali();
  final appDb = AppDatabase(NativeDatabase.memory());
  addTearDown(() async {
    await pali.close();
    await appDb.close();
  });
  if (seed != null) await seed(AnnotationRepository(appDb));

  final container = ProviderContainer(
    overrides: [
      epitakaDbProvider.overrideWith((ref) async => pali),
      translationDbProvider.overrideWith((ref, code) async => null),
      appDbProvider.overrideWith((ref) async => appDb),
      settingsProvider.overrideWith((ref) {
        final notifier = SettingsNotifier(null);
        notifier.state = const AppSettings(showTranslation: false);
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

  container
      .read(readerTabsProvider.notifier)
      .openTab(
        const ReaderTabInfo(bookId: 'Pet', bookName: 'Pet', initialParaId: 630),
      );
  await _pumpFrames(tester, 40);
  return (container: container, appDb: appDb);
}

/// Tap the sheet's Delete row, then confirm in the dialog.
Future<void> _deleteThroughSheet(WidgetTester tester) async {
  await tester.tap(find.text('Delete'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
  await tester.pumpAndSettle();
  await _pumpFrames(tester, 10);
}

void main() {
  testWidgets('tapping a highlight opens its actions; delete removes it', (
    tester,
  ) async {
    const line = '40. Tattha katamo suttavicayo?';
    const word = 'suttavicayo';
    final start = line.indexOf(word);
    late String createdId;

    final harness = await _pumpReader(
      tester,
      seed: (repo) async {
        final created = await repo.create(
          type: AnnotationType.highlight,
          bookId: 'Pet',
          bookName: 'Pet',
          paraId: 634,
          lineId: 1,
          segment: 'pali',
          startOffset: start,
          endOffset: start + word.length,
          exactText: word,
          color: HighlightColor.yellow,
        );
        createdId = created.id;
      },
    );

    expect(
      _highlightedRuns(tester),
      contains(word),
      reason: 'the stored highlight must be painted before it can be tapped',
    );

    await _tapWord(tester, word);

    // The tap opens the same action sheet the annotations list uses:
    // change color, edit / add note, delete.
    expect(find.text('Change color'), findsOneWidget);
    expect(find.text('Add Note'), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);

    await _deleteThroughSheet(tester);

    expect(find.text('Delete annotation?'), findsNothing);
    final row = await harness.appDb.getAnnotation(createdId);
    expect(row?.deletedAt, isNotNull, reason: 'the annotation is removed');
    expect(
      _highlightedRuns(tester),
      isNot(contains(word)),
      reason: 'the reader repaints without the deleted highlight',
    );
  });

  testWidgets('deleting one fragment removes the whole long selection', (
    tester,
  ) async {
    const line1 =
        'Tattha kusalehi dhammehi akusalehi dhammehi pubbāparaso sādhukaṃ '
        'upaparikkhiyati.';
    const word1 = 'pubbāparaso';
    const line2 =
        'Kiṃnu kho idaṃ suttaṃ ārabhi … pe … tehi suttehi saha '
        'adhisannaṭṭhehi yujjati udāhu na yujjatīti?';
    const word2 = 'adhisannaṭṭhehi';

    // One selection → both rows carry the same batch stamp.
    final batch = DateTime.now();
    final ids = <String>[];

    final harness = await _pumpReader(
      tester,
      seed: (repo) async {
        for (final (line, lineId, word) in [
          (line1, 1, word1),
          (line2, 2, word2),
        ]) {
          final start = line.indexOf(word);
          final created = await repo.create(
            type: AnnotationType.highlight,
            bookId: 'Pet',
            bookName: 'Pet',
            paraId: 635,
            lineId: lineId,
            segment: 'pali',
            startOffset: start,
            endOffset: start + word.length,
            exactText: word,
            color: HighlightColor.yellow,
            createdAt: batch,
          );
          ids.add(created.id);
        }
      },
    );

    expect(_highlightedRuns(tester), contains(word1));
    expect(_highlightedRuns(tester), contains(word2));

    await _tapWord(tester, word1);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    // The dialog says how many rows this selection is made of.
    expect(find.text('Delete annotation? (2)'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    await _pumpFrames(tester, 10);

    for (final id in ids) {
      final row = await harness.appDb.getAnnotation(id);
      expect(row?.deletedAt, isNotNull, reason: 'row $id is removed');
    }
    final runs = _highlightedRuns(tester);
    expect(runs, isNot(contains(word1)));
    expect(runs, isNot(contains(word2)));
  });
}
