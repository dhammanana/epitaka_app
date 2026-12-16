import 'dart:convert';

import 'package:drift/native.dart';
import 'package:epitaka/core/database/epitaka_database.dart';
import 'package:epitaka/core/providers/database_provider.dart';
import 'package:epitaka/features/ai_qa/providers/ai_qa_provider.dart';
import 'package:epitaka/features/ai_qa/services/ai_api_client.dart';
import 'package:epitaka/features/ai_qa/services/ai_qa_tool_service.dart';
import 'package:epitaka/features/ai_qa/services/tool_sutta_codes.dart';
import 'package:epitaka/features/mcp/epitaka_tool_registry.dart';
import 'package:epitaka/features/sutta_jump/providers/sutta_lookup_provider.dart';
import 'package:epitaka/features/sutta_jump/services/sutta_code_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Headings as the real database stores them: `parent` is the para_id of the
// enclosing heading, `sc_id` the code cell of the old database.
//   S-ii: 50 samyutta (no code) > 100 sutta (sn18.8) > 101 level-10 "195",
//         102 sub-heading (no code) > 103 level-10 "196"
//   A-ix: 10 vagga (an9.83-92) and, after it, 30 vagga with no code
//   Com:  a commentary book, no codes at all
//   Loop: two headings that point at each other
Future<EpitakaDatabase> _fixtureDb() async {
  final db = EpitakaDatabase(NativeDatabase.memory());
  await db.customStatement(
    'CREATE TABLE books (id INTEGER PRIMARY KEY AUTOINCREMENT, ref_id INTEGER, '
    'vri_id TEXT, book_id TEXT NOT NULL, category TEXT, nikaya TEXT, '
    'sub_nikaya TEXT, book_name TEXT, description TEXT, mula_ref TEXT, '
    'attha_ref TEXT, tika_ref TEXT, para_id INTEGER, chapter_len INTEGER)',
  );
  await db.customStatement(
    'CREATE TABLE headings (book_id TEXT NOT NULL, para_id INTEGER NOT NULL, '
    'level INTEGER, title TEXT, chapter_len INTEGER, parent INTEGER, '
    'sc_id TEXT, PRIMARY KEY (book_id, para_id))',
  );
  await db.customStatement(
    'CREATE TABLE sentences (book_id TEXT NOT NULL, para_id INTEGER NOT NULL, '
    'line_id INTEGER NOT NULL, vripara TEXT, pali TEXT, '
    'PRIMARY KEY (book_id, para_id, line_id))',
  );
  await db.customStatement(
    "INSERT INTO books(book_id, book_name) VALUES "
    "('S-ii', 'Nidānavaggapāḷi'), ('A-ix', 'Navakanipātapāḷi'), "
    "('Com', 'Atthakathā'), ('Loop', 'Loop')",
  );
  await db.customStatement(
    'INSERT INTO headings(book_id, para_id, level, title, parent, sc_id) VALUES '
    "('S-ii', 50, 3, 'Saṃyutta', 0, NULL), "
    "('S-ii', 100, 4, '8. Taṇhāsuttaṃ', 50, 'sn18.8'), "
    "('S-ii', 101, 10, '195', 100, NULL), "
    "('S-ii', 102, 5, 'Sub-heading', 100, NULL), "
    "('S-ii', 103, 10, '196', 102, NULL), "
    "('A-ix', 10, 3, 'Coded vagga', 0, 'an9.83-92'), "
    "('A-ix', 30, 3, 'Uncoded vagga', 0, NULL), "
    "('Com', 5, 2, 'Commentary section', 0, NULL), "
    "('Loop', 10, 2, 'A', 20, NULL), "
    "('Loop', 20, 2, 'B', 10, NULL)",
  );
  for (final (book, para) in const [
    ('S-ii', 101),
    ('S-ii', 103),
    ('A-ix', 35),
    ('Com', 6),
  ]) {
    await db.customStatement(
      'INSERT INTO sentences(book_id, para_id, line_id, pali) '
      'VALUES (?, ?, 1, ?)',
      [book, para, 'text $para'],
    );
  }
  return db;
}

Future<({AiQaToolService service, EpitakaDatabase db})> _makeService({
  SuttaCodeCells? cells,
}) async {
  final db = await _fixtureDb();
  final container = ProviderContainer(
    overrides: [
      epitakaDbProvider.overrideWith((ref) async => db),
      suttaCodeCellsProvider.overrideWith((ref) async => cells),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await db.close();
  });
  return (service: container.read(aiQaToolServiceProvider), db: db);
}

void main() {
  group('walker', () {
    test('a map with para_id gives its key', () {
      expect(
        collectParagraphKeys({'book_id': 'S-ii', 'para_id': 1192}),
        {('S-ii', 1192)},
      );
    });

    test('a map with only para_start uses it', () {
      expect(
        collectParagraphKeys({'book_id': 'S-ii', 'para_start': 40}),
        {('S-ii', 40)},
      );
    });

    test('para_id wins over para_start', () {
      expect(
        collectParagraphKeys({
          'book_id': 'S-ii',
          'para_id': 7,
          'para_start': 40,
        }),
        {('S-ii', 7)},
      );
    });

    test('a para_id of 0 falls back to para_start', () {
      expect(
        collectParagraphKeys({
          'book_id': 'S-ii',
          'para_id': 0,
          'para_start': 40,
        }),
        {('S-ii', 40)},
      );
    });

    test('a double paragraph number is accepted', () {
      expect(
        collectParagraphKeys({'book_id': 'S-ii', 'para_id': 12.0}),
        {('S-ii', 12)},
      );
    });

    test('an empty or missing book_id gives no key', () {
      expect(collectParagraphKeys({'book_id': '', 'para_id': 3}), isEmpty);
      expect(collectParagraphKeys({'para_id': 3}), isEmpty);
      expect(collectParagraphKeys({'book_id': 'S-ii'}), isEmpty);
    });

    test('a map nested in a list in a map in a list is found', () {
      final json = [
        {
          'query': 'x',
          'results': [
            {'book_id': 'M-i', 'para_id': 5},
            {
              'book_id': 'M-i',
              'para_id': 6,
              'context': [
                {'book_id': 'A-i', 'para_start': 9},
              ],
            },
          ],
        },
      ];
      expect(collectParagraphKeys(json), {
        ('M-i', 5),
        ('M-i', 6),
        ('A-i', 9),
      });
    });

    test('a paragraph entry without book_id takes the enclosing book_id', () {
      final json = {
        'book_id': 'S-ii',
        'para_start': 1192,
        'paragraphs': [
          {'para_id': 1192, 'lines': []},
          {'para_id': 1195, 'lines': []},
        ],
      };
      expect(collectParagraphKeys(json), {('S-ii', 1192), ('S-ii', 1195)});
    });

    test('an own book_id on a nested map beats the enclosing one', () {
      final json = {
        'book_id': 'S-ii',
        'items': [
          {'book_id': 'M-i', 'para_id': 4},
          {'para_id': 9},
        ],
      };
      expect(collectParagraphKeys(json), {('M-i', 4), ('S-ii', 9)});
    });

    test('a sibling map does not lend its book_id (get_headings shape)', () {
      final json = {
        'book': {'book_id': 'S-ii', 'book_name': 'x'},
        'headings': [
          {'para_id': 100, 'title': 't'},
        ],
      };
      expect(collectParagraphKeys(json), isEmpty);
    });

    test('applySuttaCodes gives each paragraph of a range its own code', () {
      final json =
          jsonDecode(
                '{"book_id":"S-ii","para_start":1192,"paragraphs":'
                '[{"para_id":1192},{"para_id":1195}]}',
              )
              as Map<String, dynamic>;
      applySuttaCodes(json, {
        ('S-ii', 1192): 'SN18.8',
        ('S-ii', 1195): 'SN18.9',
      });
      final paragraphs = (json['paragraphs'] as List).cast<Map>();
      expect(json['sutta_code'], 'SN18.8');
      expect(paragraphs[0]['sutta_code'], 'SN18.8');
      expect(paragraphs[1]['sutta_code'], 'SN18.9');
    });

    test('applySuttaCodes sets the field on a matching map', () {
      final json = {'book_id': 'S-ii', 'para_id': 1192};
      applySuttaCodes(json, {('S-ii', 1192): 'SN18.8'});
      expect(json['sutta_code'], 'SN18.8');
    });

    test('the code sits right after the paragraph key', () {
      final json = <String, dynamic>{
        'book_id': 'S-ii',
        'para_id': 5,
        'text': 'x',
      };
      applySuttaCodes(json, {('S-ii', 5): 'SN18.8'});
      expect(json.keys.toList(), ['book_id', 'para_id', 'sutta_code', 'text']);
    });

    test('applySuttaCodes keeps an existing sutta_code', () {
      final json = {'book_id': 'S-ii', 'para_id': 1192, 'sutta_code': 'X'};
      applySuttaCodes(json, {('S-ii', 1192): 'SN18.8'});
      expect(json['sutta_code'], 'X');
    });

    test('applySuttaCodes adds no field for a key with no code', () {
      final json = {'book_id': 'S-ii', 'para_id': 1};
      applySuttaCodes(json, {('S-ii', 1192): 'SN18.8'});
      expect(json.containsKey('sutta_code'), isFalse);
    });

    test('applySuttaCodes sets both maps that share a key, at any depth', () {
      final json = [
        {'book_id': 'S-ii', 'para_id': 1192},
        {
          'hits': [
            {'book_id': 'S-ii', 'para_start': 1192},
          ],
        },
      ];
      applySuttaCodes(json, {('S-ii', 1192): 'SN18.8'});
      expect((json[0] as Map)['sutta_code'], 'SN18.8');
      final inner = ((json[1] as Map)['hits'] as List).single as Map;
      expect(inner['sutta_code'], 'SN18.8');
    });
  });
  group('service', () {
    test('a paragraph on a sutta heading gets its code, and so does its child',
        () async {
      final (:service, db: _) = await _makeService();
      expect(await service.suttaCodeAt('S-ii', 100), 'SN18.8');
      expect(await service.suttaCodeAt('S-ii', 101), 'SN18.8');
    });

    test('a paragraph inside the sutta takes the sutta code', () async {
      final (:service, db: _) = await _makeService();
      expect(await service.suttaCodeAt('S-ii', 100), 'SN18.8');
      // 105 lies after the last heading, which is the level-10 child of the
      // uncoded sub-heading: the walk goes up to the sutta.
      expect(await service.suttaCodeAt('S-ii', 105), 'SN18.8');
    });

    test('an uncoded sub-heading inside a coded sutta walks up to it',
        () async {
      final (:service, db: _) = await _makeService();
      expect(await service.suttaCodeAt('S-ii', 102), 'SN18.8');
      expect(await service.suttaCodeAt('S-ii', 103), 'SN18.8');
    });

    test('an uncoded vagga does not borrow the code of the vagga before it',
        () async {
      final (:service, db: _) = await _makeService();
      expect(await service.suttaCodeAt('A-ix', 12), 'AN9.83-92');
      expect(await service.suttaCodeAt('A-ix', 35), isNull);
    });

    test('a paragraph before the first heading has no code', () async {
      final (:service, db: _) = await _makeService();
      expect(await service.suttaCodeAt('S-ii', 5), isNull);
    });

    test('a heading that holds no code and has no parent gives null', () async {
      final (:service, db: _) = await _makeService();
      expect(await service.suttaCodeAt('S-ii', 60), isNull);
    });

    test('a commentary book has no code', () async {
      final (:service, db: _) = await _makeService();
      expect(await service.suttaCodeAt('Com', 6), isNull);
    });

    test('an unknown book gives null', () async {
      final (:service, db: _) = await _makeService();
      expect(await service.suttaCodeAt('Nope', 6), isNull);
    });

    test('a parent loop ends and gives null', () async {
      final (:service, db: _) = await _makeService();
      expect(await service.suttaCodeAt('Loop', 15), isNull);
    });

    test('cells that fit beat a stale database code', () async {
      final cells = SuttaCodeCells.parse(
        'S-ii\t100\t8. Taṇhāsuttaṃ\tsn18.9\n',
      );
      final (:service, db: _) = await _makeService(cells: cells);
      expect(await service.suttaCodeAt('S-ii', 101), 'SN18.9');
    });

    test('cells that do not fit leave the database code in use', () async {
      final cells = SuttaCodeCells.parse(
        'S-ii\t100\tAnother title\tsn18.9\n',
      );
      final (:service, db: _) = await _makeService(cells: cells);
      expect(await service.suttaCodeAt('S-ii', 101), 'SN18.8');
    });
  });

  group('dispatch', () {
    test('a paragraph result inside a coded sutta carries sutta_code',
        () async {
      final (:service, db: _) = await _makeService();
      final result = await dispatchTool(service, 'get_paragraph_content', {
        'book_id': 'S-ii',
        'para_start': 101,
      });
      expect(result.success, isTrue);
      final json = jsonDecode(result.data) as Map<String, dynamic>;
      expect(json['sutta_code'], 'SN18.8');
      expect(json['paragraphs'], isNotEmpty);
    });

    test('every paragraph of a range result carries the code', () async {
      final (:service, db: _) = await _makeService();
      final result = await dispatchTool(service, 'get_paragraph_content', {
        'book_id': 'S-ii',
        'para_start': 101,
        'para_end': 103,
      });
      final json = jsonDecode(result.data) as Map<String, dynamic>;
      final paragraphs = (json['paragraphs'] as List).cast<Map>();
      expect(paragraphs, hasLength(2));
      expect(paragraphs.map((p) => p['sutta_code']), everyElement('SN18.8'));
    });

    test('a result for a commentary book carries none', () async {
      final (:service, db: _) = await _makeService();
      final result = await dispatchTool(service, 'get_paragraph_content', {
        'book_id': 'Com',
        'para_start': 6,
      });
      expect(result.success, isTrue);
      expect(result.data, isNot(contains('sutta_code')));
    });

    test('a failed result comes back as the same object', () async {
      final (:service, db: _) = await _makeService();
      const failed = ToolResult(
        success: false,
        data: '[]',
        errorMessage: 'boom',
      );
      expect(identical(await service.withSuttaCodes(failed), failed), isTrue);
    });

    test('a result whose data is not JSON comes back as the same object',
        () async {
      final (:service, db: _) = await _makeService();
      const text = ToolResult(success: true, data: 'not json {');
      expect(identical(await service.withSuttaCodes(text), text), isTrue);
    });

    test('a database error leaves the result as it was', () async {
      final (:service, :db) = await _makeService();
      await db.customStatement('DROP TABLE headings');
      final result = await dispatchTool(service, 'get_paragraph_content', {
        'book_id': 'S-ii',
        'para_start': 101,
      });
      expect(result.success, isTrue);
      expect(result.data, isNot(contains('sutta_code')));
    });
  });

  group('get_headings', () {
    test('a coded heading shows its code and others keep their keys',
        () async {
      final (:service, db: _) = await _makeService();
      final result = await dispatchTool(service, 'get_headings', {
        'book_id': 'S-ii',
      });
      expect(result.success, isTrue);
      final json = jsonDecode(result.data) as Map<String, dynamic>;
      final rows = {
        for (final r in (json['headings'] as List).cast<Map<String, dynamic>>())
          r['para_id'] as int: r,
      };
      expect(rows[100]!['sutta_code'], 'SN18.8');
      expect(rows[50]!.containsKey('sutta_code'), isFalse);
      expect(rows[101]!.containsKey('sutta_code'), isFalse);
      expect(rows[102]!.containsKey('sutta_code'), isFalse);
      expect(rows[100]!.keys.toSet(), {
        'para_id',
        'title',
        'level',
        'parent',
        'sutta_code',
      });
      expect(rows[50]!.keys.toSet(), {'para_id', 'title', 'level', 'parent'});
    });
  });

  group('prompts', () {
    test('the tool prompt carries the sutta number rule', () {
      expect(kAiDefaultToolSystemPrompt, contains(kAiSuttaNumberRule));
    });

    test('both answer modes carry the sutta number rule', () {
      for (final orthodox in [true, false]) {
        final prompt = AiQaNotifier.buildAnswerSystemPromptForTest(
          orthodoxMode: orthodox,
        );
        expect(prompt, contains(kAiSuttaNumberRule));
      }
    });

    test('the rule explains the alias and group forms', () {
      expect(kAiSuttaNumberRule, contains('AN9.83-92 = AN9.83'));
      expect(kAiSuttaNumberRule, contains('never a second sutta'));
    });

    test('the rule names the field and the two limits', () {
      expect(kAiSuttaNumberRule, contains('sutta_code'));
      expect(kAiSuttaNumberRule, contains('Never work out'));
      expect(kAiSuttaNumberRule, contains('title and book only'));
    });
  });
}
