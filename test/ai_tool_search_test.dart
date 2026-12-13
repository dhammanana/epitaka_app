// Tests for the shared AI tool search used by Gavesana and Vīmaṃsā.
//
// Coverage:
//   * `search_tipitaka` finds passages via the ENGLISH TRANSLATION when the
//     term never appears in the Pāli (the "I couldn't get what I need"
//     case — previously the LIKE search only covered `s.pali`)
//   * diacritic-insensitive LIKE matching: "sankhara" ↔ "saṅkhāra" ↔
//     "saṅkhārā" all pool and score the same paragraph
//   * `search_tipitaka_batch` merges hits from several terms
//   * `extractSearchTerms` surfaces the exact terms the AI queried, in
//     order and deduplicated, so the Gavesana results header can render
//     them as tappable chips
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:epitaka/core/database/app_database.dart';
import 'package:epitaka/core/database/epitaka_database.dart';
import 'package:epitaka/core/database/translation_database.dart';
import 'package:epitaka/core/providers/app_db_provider.dart';
import 'package:epitaka/core/providers/database_provider.dart';
import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/features/ai_qa/models/ai_qa_models.dart';
import 'package:epitaka/features/ai_qa/services/ai_qa_tool_service.dart';
import 'package:epitaka/features/gavesana/providers/ai_search_provider.dart';
import 'package:epitaka/features/search/services/regex_search.dart'
    show RegexTooSlow;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

const _paliSentences = <(String, int, int, String)>[
  ('dn1', 1, 1, 'cakkhuñca paṭicca rūpe ca'),
  ('dn1', 2, 1, 'sabbe saṅkhārā aniccā'),
  ('dn1', 3, 1, 'dānaṃ dadāti saṃghassa'),
  ('dn1', 4, 1, 'namo tassa bhagavato'),
];

const _enSentences = <(String, int, int, String)>[
  ('dn1', 1, 1, 'dependent on the eye and forms'),
  ('dn1', 2, 1, 'all conditioned things are impermanent'),
  ('dn1', 3, 1, 'he gives a gift to the sangha'),
  ('dn1', 4, 1, 'homage to the blessed one'),
];

/// In-memory Tipiṭaka fixture (real bundled-DB schemas, Roman Pāḷi with
/// diacritics) — same shape as `search_fts_test.dart`.
Future<EpitakaDatabase> _fixtureEpitakaDb() async {
  final db = EpitakaDatabase(NativeDatabase.memory());
  await db.customStatement('''
    CREATE TABLE books (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      ref_id INTEGER,
      vri_id TEXT,
      book_id TEXT NOT NULL,
      category TEXT,
      nikaya TEXT,
      sub_nikaya TEXT,
      book_name TEXT,
      description TEXT,
      mula_ref TEXT,
      attha_ref TEXT,
      tika_ref TEXT,
      para_id INTEGER,
      chapter_len INTEGER
    )
  ''');
  await db.customStatement('''
    CREATE TABLE headings (
      book_id TEXT NOT NULL,
      para_id INTEGER NOT NULL,
      level INTEGER,
      title TEXT,
      chapter_len INTEGER,
      parent INTEGER,
      sc_id TEXT,
      PRIMARY KEY (book_id, para_id)
    )
  ''');
  await db.customStatement('''
    CREATE TABLE sentences (
      book_id TEXT NOT NULL,
      para_id INTEGER NOT NULL,
      line_id INTEGER NOT NULL,
      vripara TEXT,
      pali TEXT,
      PRIMARY KEY (book_id, para_id, line_id)
    )
  ''');

  await db.customStatement(
    "INSERT INTO books(book_id, category, nikaya, book_name) "
    "VALUES ('dn1', 'Mūla', 'Sutta Piṭaka', 'Dīgha Nikāya')",
  );
  await db.customStatement(
    "INSERT INTO headings(book_id, para_id, level, title) "
    "VALUES ('dn1', 1, 1, 'Dīgha Nikāya')",
  );

  for (final (bookId, paraId, lineId, pali) in _paliSentences) {
    await db.customStatement(
      'INSERT INTO sentences(book_id, para_id, line_id, pali) '
      'VALUES (?, ?, ?, ?)',
      [bookId, paraId, lineId, pali],
    );
  }
  return db;
}

/// In-memory English-translation fixture (real `sentences` schema). The
/// translations are ENGLISH so terms like "generosity" that never appear
/// in the Pāli can still be found.
Future<TranslationDatabase> _fixtureTranslationDb() async {
  final db = TranslationDatabase(NativeDatabase.memory());
  for (final (bookId, paraId, lineId, translation) in _enSentences) {
    await db.customStatement(
      'INSERT INTO sentences(book_id, para_id, line_id, translation) '
      'VALUES (?, ?, ?, ?)',
      [bookId, paraId, lineId, translation],
    );
  }
  return db;
}

/// Write the same fixture rows to real SQLite files in [dir] so the off-thread
/// `likeScanColumn` can open them on its own read-only `sqlite3` connection.
void _writeFixtureFiles(Directory dir) {
  final epiFile = raw_sqlite.sqlite3.open(p.join(dir.path, 'epitaka.db'));
  try {
    epiFile.execute('''
      CREATE TABLE books (
        book_id TEXT NOT NULL,
        book_name TEXT
      )
    ''');
    epiFile.execute('''
      CREATE TABLE sentences (
        book_id TEXT NOT NULL,
        para_id INTEGER NOT NULL,
        line_id INTEGER NOT NULL,
        pali TEXT,
        PRIMARY KEY (book_id, para_id, line_id)
      )
    ''');
    epiFile.execute(
      "INSERT INTO books(book_id, book_name) VALUES ('dn1', 'Dīgha Nikāya')",
    );
    final stmt = epiFile.prepare(
      'INSERT INTO sentences(book_id, para_id, line_id, pali) '
      'VALUES (?, ?, ?, ?)',
    );
    try {
      for (final (bookId, paraId, lineId, pali) in _paliSentences) {
        stmt.execute([bookId, paraId, lineId, pali]);
      }
    } finally {
      stmt.dispose();
    }
  } finally {
    epiFile.dispose();
  }

  final transFile = raw_sqlite.sqlite3.open(p.join(dir.path, 'epitaka_en.db'));
  try {
    transFile.execute('''
      CREATE TABLE sentences (
        book_id TEXT NOT NULL,
        para_id INTEGER NOT NULL,
        line_id INTEGER NOT NULL,
        translation TEXT,
        PRIMARY KEY (book_id, para_id, line_id)
      )
    ''');
    final stmt = transFile.prepare(
      'INSERT INTO sentences(book_id, para_id, line_id, translation) '
      'VALUES (?, ?, ?, ?)',
    );
    try {
      for (final (bookId, paraId, lineId, translation) in _enSentences) {
        stmt.execute([bookId, paraId, lineId, translation]);
      }
    } finally {
      stmt.dispose();
    }
  } finally {
    transFile.dispose();
  }
}

/// Redirect an incoming database path to the matching fixture file inside
/// [dirPath] and run the real default off-thread scan.
AiLikeScanFn _fixtureLikeScan(String dirPath) {
  return (
    String dbPath, {
    required String column,
    required String query,
    Set<String>? bookIds,
    required bool joinBooks,
  }) => defaultAiLikeScan(
    p.join(dirPath, p.basename(dbPath)),
    column: column,
    query: query,
    bookIds: bookIds,
    joinBooks: joinBooks,
  );
}

void main() {
  late Directory fixtureDir;
  late AppDatabase appDb;
  late EpitakaDatabase epiDb;
  late TranslationDatabase transDb;
  late ProviderContainer container;
  late AiQaToolService service;

  setUp(() async {
    fixtureDir = await Directory.systemTemp.createTemp('ai_tool_search_');
    _writeFixtureFiles(fixtureDir);
    appDb = AppDatabase(NativeDatabase.memory());
    epiDb = await _fixtureEpitakaDb();
    transDb = await _fixtureTranslationDb();
    container = ProviderContainer(
      overrides: [
        appDbProvider.overrideWith((ref) async => appDb),
        epitakaDbProvider.overrideWith((ref) async => epiDb),
        translationDbProvider('en').overrideWith((ref) async => transDb),
        settingsProvider.overrideWith((ref) => SettingsNotifier(null)),
        aiLikeScanProvider.overrideWithValue(_fixtureLikeScan(fixtureDir.path)),
      ],
    );
    service = container.read(aiQaToolServiceProvider);
    addTearDown(container.dispose);
  });

  tearDown(() async {
    await appDb.close();
    await transDb.close();
    await epiDb.close();
    if (await fixtureDir.exists()) {
      await fixtureDir.delete(recursive: true);
    }
  });

  /// (bookId, paraId) hits parsed out of a search tool result.
  Set<(String, int)> hits(ToolResult result) {
    final parsed = jsonDecode(result.data);
    if (parsed is! List) return {};
    return {
      for (final item in parsed)
        if (item is Map)
          ((item['book_id'] as String?) ?? '', (item['para_id'] as num?)?.toInt() ?? -1),
    };
  }

  group('search_tipitaka — translation-aware', () {
    test('an English term matches the translation even when the Pāli has no '
        'verbatim match', () async {
      // "gift" appears only in the translation (para 3: 'he gives a gift').
      final result =
          await service.searchTipitaka({'query': 'gives a gift'});
      expect(result.success, isTrue, reason: result.errorMessage);
      expect(hits(result), contains(('dn1', 3)));
    });

    test('English-only query returns translation hits', () async {
      final result = await service.searchTipitaka({'query': 'impermanent'});
      expect(result.success, isTrue);
      expect(hits(result), contains(('dn1', 2)));
    });

    test('Pāli term with diacritics finds the paragraph', () async {
      final result = await service.searchTipitaka({'query': 'saṅkhāra'});
      expect(hits(result), contains(('dn1', 2)));
    });

    test('ASCII Pāli term finds the diacritic text (diacritic-insensitive)',
        () async {
      final result = await service.searchTipitaka({'query': 'sankhara'});
      expect(hits(result), contains(('dn1', 2)));
    });
  });

  group('search_tipitaka_batch — merged results', () {
    test('hits from several terms are merged and deduplicated', () async {
      final result = await service.searchTipitakaBatch({
        'queries': ['impermanent', 'gift', 'impermanent'],
      });
      expect(result.success, isTrue, reason: result.errorMessage);
      expect(hits(result), contains(('dn1', 2)));
      expect(hits(result), contains(('dn1', 3)));
    });
  });

  group('extractSearchTerms — chips data', () {
    test('pulls query terms in order, deduplicated case-insensitively',
        () async {
      final logs = [
        const ToolCallLog(
          toolName: 'search_tipitaka_batch',
          arguments: {'queries': ['dāna', 'giving', 'DĀNA']},
          resultSummary: '',
        ),
        const ToolCallLog(
          toolName: 'search_by_category',
          arguments: {
            'queries': ['dukkara dāna'],
            'categories': ['sutta'],
          },
          resultSummary: '',
        ),
        const ToolCallLog(
          toolName: 'get_dictionary',
          arguments: {'term': 'dāna'},
          resultSummary: '',
        ),
        const ToolCallLog(
          toolName: 'search_tipitaka',
          arguments: {'query': 'supreme offering'},
          resultSummary: '',
        ),
      ];
      expect(
        extractSearchTerms(logs),
        ['dāna', 'giving', 'dukkara dāna', 'supreme offering'],
      );
    });

    test('non-search tools contribute nothing', () async {
      const logs = [
        ToolCallLog(
          toolName: 'get_paragraph_content',
          arguments: {'book_id': 'dn1', 'para_start': 1, 'para_end': 5},
          resultSummary: '',
        ),
      ];
      expect(extractSearchTerms(logs), isEmpty);
    });
  });

  group('search_tipitaka — uses the search index', () {
    setUp(() async {
      await appDb.buildSearchIndex(epiDb);
    });

    test('uses search_fts instead of falling back to LIKE', () async {
      final result = await service.searchTipitaka({'query': 'saṅkhāra'});
      expect(result.success, isTrue, reason: result.errorMessage);
      expect(hits(result), contains(('dn1', 2)));
      final rows = (jsonDecode(result.data) as List)
          .cast<Map<String, dynamic>>();
      expect(rows, isNotEmpty);
      for (final row in rows) {
        expect(row['search_method'], startsWith('fts'));
      }
    });
  });

  group('search_tipitaka — index error and fallback', () {
    ProviderContainer scopedContainer(AiLikeScanFn scan) {
      final c = ProviderContainer(
        overrides: [
          appDbProvider.overrideWith((ref) async => appDb),
          epitakaDbProvider.overrideWith((ref) async => epiDb),
          translationDbProvider('en').overrideWith((ref) async => transDb),
          settingsProvider.overrideWith((ref) => SettingsNotifier(null)),
          aiLikeScanProvider.overrideWithValue(scan),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('the English translation index is used the same way', () async {
      await appDb.buildSearchIndex(epiDb);
      await appDb.buildTranslationSearchIndex('en', transDb);
      final result = await service.searchTipitaka({'query': 'gift'});
      expect(result.success, isTrue, reason: result.errorMessage);
      expect(hits(result), contains(('dn1', 3)));
      final rows = (jsonDecode(result.data) as List)
          .cast<Map<String, dynamic>>();
      expect(rows, isNotEmpty);
      for (final row in rows) {
        expect(row['search_method'], startsWith('fts'));
      }
    });

    test('a broken index statement fails instead of falling back', () async {
      await appDb.buildSearchIndex(epiDb);
      await appDb.customStatement('DROP TABLE search_fts_map');
      var slowCalls = 0;
      final c = scopedContainer((
        String dbPath, {
        required String column,
        required String query,
        Set<String>? bookIds,
        required bool joinBooks,
      }) async {
        slowCalls++;
        return const [];
      });
      final result = await c
          .read(aiQaToolServiceProvider)
          .searchTipitaka({'query': 'saṅkhāra'});
      expect(result.success, isFalse);
      expect(result.errorMessage, contains('search_fts_map'));
      expect(slowCalls, 0);
    });

    test('a missing index falls back to the real slow search', () async {
      var slowCalls = 0;
      final c = scopedContainer((
        String dbPath, {
        required String column,
        required String query,
        Set<String>? bookIds,
        required bool joinBooks,
      }) async {
        slowCalls++;
        return _fixtureLikeScan(fixtureDir.path)(
          dbPath,
          column: column,
          query: query,
          bookIds: bookIds,
          joinBooks: joinBooks,
        );
      });
      final result = await c
          .read(aiQaToolServiceProvider)
          .searchTipitaka({'query': 'saṅkhāra'});
      expect(result.success, isTrue, reason: result.errorMessage);
      expect(hits(result), contains(('dn1', 2)));
      expect(slowCalls, greaterThan(0));
    });

    test('a batch whose every query failed returns the failure', () async {
      await appDb.buildSearchIndex(epiDb);
      await appDb.customStatement('DROP TABLE search_fts_map');
      var slowCalls = 0;
      final c = scopedContainer((
        String dbPath, {
        required String column,
        required String query,
        Set<String>? bookIds,
        required bool joinBooks,
      }) async {
        slowCalls++;
        return const [];
      });
      final result = await c
          .read(aiQaToolServiceProvider)
          .searchTipitakaBatch({'queries': ['saṅkhāra', 'anicca']});
      expect(result.success, isFalse);
      expect(result.errorMessage, contains('search_fts_map'));
      expect(slowCalls, 0);
    });

    test('search_by_category returns the failure when every query failed',
        () async {
      await appDb.buildSearchIndex(epiDb);
      await appDb.customStatement('DROP TABLE search_fts_map');
      final c = scopedContainer((
        String dbPath, {
        required String column,
        required String query,
        Set<String>? bookIds,
        required bool joinBooks,
      }) async {
        return const [];
      });
      final result = await c
          .read(aiQaToolServiceProvider)
          .searchByCategory({'queries': ['saṅkhāra'], 'nikayas': ['dn']});
      expect(result.success, isFalse);
      expect(result.errorMessage, contains('search_fts_map'));
    });

    test('a failing translation scan skips that language, Pāli hits stand',
        () async {
      final c = scopedContainer((
        String dbPath, {
        required String column,
        required String query,
        Set<String>? bookIds,
        required bool joinBooks,
      }) async {
        if (column == 'translation') {
          throw Exception('trans boom');
        }
        return _fixtureLikeScan(fixtureDir.path)(
          dbPath,
          column: column,
          query: query,
          bookIds: bookIds,
          joinBooks: joinBooks,
        );
      });
      final result = await c
          .read(aiQaToolServiceProvider)
          .searchTipitaka({'query': 'saṅkhāra'});
      expect(result.success, isTrue, reason: result.errorMessage);
      expect(hits(result), contains(('dn1', 2)));
    });
  });

  group('slow LIKE search — off-thread, queued and bounded', () {
    test('runs off the window thread so a 100 ms timer still fires', () async {
      final bigPath = p.join(fixtureDir.path, 'big_epitaka.db');
      final db = raw_sqlite.sqlite3.open(bigPath);
      try {
        db.execute('CREATE TABLE books (book_id TEXT NOT NULL, book_name TEXT)');
        db.execute('''
          CREATE TABLE sentences (
            book_id TEXT NOT NULL,
            para_id INTEGER NOT NULL,
            line_id INTEGER NOT NULL,
            pali TEXT,
            PRIMARY KEY (book_id, para_id, line_id)
          )
        ''');
        // Spread 20,000 ~300-char paragraphs across 200 books (100 per book)
        // so none hit the 150-per-book cap and all 20,000 rows are scored.
        final paragraph =
            'sukhaṃ viharati bhikkhu kāye kāyānupassī ' * 7 + 'sukhaṃ aniccaṃ';
        db.execute('BEGIN');
        final bookStmt = db.prepare(
          'INSERT INTO books(book_id, book_name) VALUES (?, ?)',
        );
        final sentStmt = db.prepare(
          'INSERT INTO sentences(book_id, para_id, line_id, pali) '
          'VALUES (?, ?, 1, ?)',
        );
        try {
          for (var b = 0; b < 200; b++) {
            final bid = 'b$b';
            bookStmt.execute([bid, 'Book $b']);
            for (var para = 1; para <= 100; para++) {
              sentStmt.execute([bid, para, paragraph]);
            }
          }
        } finally {
          bookStmt.dispose();
          sentStmt.dispose();
        }
        db.execute('COMMIT');
      } finally {
        db.dispose();
      }

      // Use the un-overridden default provider function.
      final plainContainer = ProviderContainer();
      addTearDown(plainContainer.dispose);
      final defaultScan = plainContainer.read(aiLikeScanProvider);

      var timerFired = false;
      final timer = Timer(const Duration(milliseconds: 100), () {
        timerFired = true;
      });
      addTearDown(timer.cancel);

      final rows = await defaultScan(
        bigPath,
        column: 'pali',
        query: 'sukha',
        joinBooks: true,
      );
      timer.cancel();

      expect(rows.length, 20000);
      expect(timerFired, isTrue);
    });

    test('slow searches run one at a time across a parallel batch', () async {
      final events = <String>[];
      final gates = <Completer<void>>[];
      final started = StreamController<int>.broadcast();
      var nextId = 0;

      final queueContainer = ProviderContainer(
        overrides: [
          appDbProvider.overrideWith((ref) async => appDb),
          epitakaDbProvider.overrideWith((ref) async => epiDb),
          translationDbProvider('en').overrideWith((ref) async => transDb),
          settingsProvider.overrideWith((ref) => SettingsNotifier(null)),
          aiLikeScanProvider.overrideWithValue((
            String dbPath, {
            required String column,
            required String query,
            Set<String>? bookIds,
            required bool joinBooks,
          }) async {
            final id = ++nextId;
            final gate = Completer<void>();
            gates.add(gate);
            events.add('start $id');
            started.add(id);
            await gate.future;
            events.add('end $id');
            return const [];
          }),
        ],
      );
      addTearDown(queueContainer.dispose);
      addTearDown(started.close);

      final batchFuture = queueContainer
          .read(aiQaToolServiceProvider)
          .searchTipitakaBatch({
            'queries': ['sukha', 'dukkha', 'metta'],
          });

      // 3 queries × 2 columns (Pāli + English translation) = 6 queued scans.
      for (var i = 0; i < 6; i++) {
        while (gates.length <= i) {
          await started.stream.first;
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
        gates[i].complete();
      }

      final result = await batchFuture;
      expect(result.success, isTrue, reason: result.errorMessage);
      expect(events, [
        'start 1',
        'end 1',
        'start 2',
        'end 2',
        'start 3',
        'end 3',
        'start 4',
        'end 4',
        'start 5',
        'end 5',
        'start 6',
        'end 6',
      ]);
    });

    test('stops with RegexTooSlow past its time limit and returns a failed '
        'ToolResult', () async {
      expect(
        () => likeScanColumn(
          p.join(fixtureDir.path, 'epitaka.db'),
          column: 'pali',
          query: 'saṅkhāra',
          joinBooks: true,
          limit: Duration.zero,
        ),
        throwsA(isA<RegexTooSlow>()),
      );

      final slowContainer = ProviderContainer(
        overrides: [
          appDbProvider.overrideWith((ref) async => appDb),
          epitakaDbProvider.overrideWith((ref) async => epiDb),
          translationDbProvider('en').overrideWith((ref) async => transDb),
          settingsProvider.overrideWith((ref) => SettingsNotifier(null)),
          aiLikeScanProvider.overrideWithValue((
            String dbPath, {
            required String column,
            required String query,
            Set<String>? bookIds,
            required bool joinBooks,
          }) async {
            throw const RegexTooSlow();
          }),
        ],
      );
      addTearDown(slowContainer.dispose);

      final result = await slowContainer
          .read(aiQaToolServiceProvider)
          .searchTipitaka({'query': 'saṅkhāra'});
      expect(result.success, isFalse);
      expect(result.errorMessage?.toLowerCase(), contains('too long'));
    });
  });
}
