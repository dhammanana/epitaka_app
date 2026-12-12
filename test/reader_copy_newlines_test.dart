/// Copying a passage selected across several lines must keep its line breaks.
///
/// The reader draws each Pāli line (or each joined block of a paragraph) as
/// its own selectable widget, and Flutter's SelectionArea concatenates the
/// selected widgets' text with NO separator. Copy therefore has to rebuild the
/// lines from the book data; when that matching failed, Copy fell back to the
/// concatenated selection and the passage was pasted as one long line.
///
/// The order of the drawn widgets depends on the display mode — line-by-line
/// draws Pāli then translation per line, while side-by-side (and the joined
/// modes) draw one block of Pāli per paragraph, then one block per translation
/// language — so each mode is checked here. Real rows: Peṭakopadesa 636.
library;

import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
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
import 'package:epitaka/shared/utils/copy_types.dart';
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

/// In-memory clipboard backing the platform-channel mock below.
String? _clipboardText;

void _mockClipboard(WidgetTester tester) {
  _clipboardText = null;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      switch (call.method) {
        case 'Clipboard.setData':
          _clipboardText = (call.arguments as Map)['text'] as String?;
          return null;
        case 'Clipboard.getData':
          return _clipboardText == null
              ? null
              : {'text': _clipboardText};
      }
      return null;
    },
  );
  // The rich-copy plugin call never returns on the fake clock; fail it at
  // once so Copy falls back to the plain system clipboard above.
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('net.cubiclab.clipboard/methods'),
    (call) async => throw MissingPluginException('mocked in test'),
  );
}

/// The clipboard text after Copy ran, as non-empty lines.
Future<List<String>> _copiedLines() async {
  final data = await Clipboard.getData(Clipboard.kTextPlain);
  return (data?.text ?? '')
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
}

/// Pumps the reader on Peṭakopadesa, selects from the middle of para 636 line
/// 1 to the middle of line 2 (two drawn lines apart), runs the Copy command
/// the context menu runs, and returns the clipboard's non-empty lines.
Future<List<String>> _copySelection(
  WidgetTester tester, {
  required bool showPali,
  required TranslationDisplayMode mode,
}) async {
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
          copyIncludeLink: false,
        );
        return notifier;
      }),
    ],
  );
  addTearDown(container.dispose);

  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  WidgetRef? widgetRef;
  final router = buildRouter();
  router.go('/reader');
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: Consumer(
        builder: (context, ref, _) {
          widgetRef = ref;
          return MaterialApp.router(
            routerConfig: router,
            supportedLocales: AppLocalizationsDelegate.supportedLocales,
            localizationsDelegates: const [
              AppLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();

  container.read(readerTabsProvider.notifier).openTab(
    const ReaderTabInfo(bookId: 'Pet', bookName: 'Pet', initialParaId: 636),
  );
  await _pumpFrames(tester, 40);

  // Para 636 line 1 "… kilese …" to line 2 "… desitaṃ …": two lines of the
  // same paragraph. Lowercase needles, because the side-by-side block is
  // painted lower-cased as a whole.
  _mockClipboard(tester);
  final start = _wordCenter(tester, showPali ? 'kilese' : 'According');
  final end = _wordCenter(tester, showPali ? 'desitaṃ' : 'taught');
  final gesture = await tester.startGesture(start);
  await tester.pump(const Duration(milliseconds: 700));
  await gesture.moveTo(end);
  await tester.pump(const Duration(milliseconds: 200));
  await gesture.up();
  await _pumpFrames(tester, 5);

  final selection = container.read(readerSelectionProvider);
  final plainText = selection.lastSelectedContent?.plainText ?? '';
  expect(
    plainText.trim(),
    isNotEmpty,
    reason: 'the drag must select text',
  );

  final context = tester.element(find.byType(Navigator).first);
  await ReaderCopyService.copySelectedContent(
    ref: widgetRef!,
    context: context,
    scope: CopyScope.both,
    addQuote: false,
    lastSelectedContent: selection.lastSelectedContent,
    visibleStartIndex: selection.visibleStartIndex,
    visibleEndIndex: selection.visibleEndIndex,
  );

  final lines = await _copiedLines();
  expect(lines, isNotEmpty, reason: 'Copy must put text on the clipboard');
  return lines;
}

void main() {
  for (final showPali in [true, false]) {
    for (final mode in [
      TranslationDisplayMode.sideBySide,
      TranslationDisplayMode.lineByLine,
    ]) {
      final label = '${showPali ? 'Pāli + English' : 'English'} ${mode.name}';
      testWidgets('copying a selection across lines keeps line breaks ($label)',
          (tester) async {
        final lines = await _copySelection(
          tester,
          showPali: showPali,
          mode: mode,
        );

        // The old bug: the fallback pasted the SelectionArea concatenation
        // with no separator, so the two lines came back as one long line.
        expect(
          lines.length,
          greaterThanOrEqualTo(2),
          reason: 'the copied passage must have one line per drawn line',
        );
        if (showPali) {
          // From the selection start in line 1 to the line's end…
          expect(lines.first, 'kilese ādimhi tattha deseti.',
              reason: 'the first selected line starts where the drag started');
          // …and through "Kiṃ desitaṃ?" in line 2, from the book text, not
          // the painted (lower-cased) text.
          expect(
            lines.last,
            'Kiṃ desitaṃ',
            reason: 'the second line is rebuilt from the book data and ends '
                'where the drag ended',
          );
        } else {
          expect(
            lines.first,
            'According as the Blessed One teaches defilement there in the '
            'beginning, it should be scrutinized as follows:',
            reason: 'the first selected translation line starts where the '
                'drag started',
          );
          expect(lines.last, 'What is taught',
              reason: 'the second line ends where the drag ended');
        }
      });
    }
  }
}
