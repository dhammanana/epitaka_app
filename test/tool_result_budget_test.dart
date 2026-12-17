import 'dart:convert';

import 'package:epitaka/features/ai_qa/services/tool_result_budget.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('capFor', () {
    test('splits the remaining budget across the batch', () {
      expect(
        ToolResultBudget.capFor(
          remainingBudget: 10000,
          remainingResults: 2,
          perResultLimit: 0,
        ),
        5000,
      );
      expect(
        ToolResultBudget.capFor(
          remainingBudget: 100,
          remainingResults: 10,
          perResultLimit: 0,
        ),
        10,
      );
    });

    test('honours the per-result limit', () {
      expect(
        ToolResultBudget.capFor(
          remainingBudget: 10000,
          remainingResults: 2,
          perResultLimit: 3000,
        ),
        3000,
      );
    });

    test('returns zero when the budget is exhausted', () {
      expect(
        ToolResultBudget.capFor(
          remainingBudget: 0,
          remainingResults: 2,
          perResultLimit: 3000,
        ),
        0,
      );
      expect(
        ToolResultBudget.capFor(
          remainingBudget: -5,
          remainingResults: 2,
          perResultLimit: 0,
        ),
        0,
      );
    });
  });

  group('fit', () {
    test('leaves data under the limit untouched', () {
      const data = '{"a":1}';
      expect(ToolResultBudget.fit(data, 100), data);
    });

    test('returns a short note when the budget is exhausted', () {
      final fitted = ToolResultBudget.fit('{"a":1}', 0);
      final decoded = jsonDecode(fitted) as Map<String, dynamic>;
      expect(decoded['_truncated'], isTrue);
      expect(decoded['note'], contains('budget exhausted'));
    });

    test('drops whole result items and keeps valid JSON', () {
      final data = jsonEncode({
        'results': [
          for (var i = 0; i < 50; i++)
            {'para_id': i, 'text': 'paragraph ${'x' * 400}'},
        ],
      });
      const limit = 4000;

      final fitted = ToolResultBudget.fit(data, limit);
      expect(fitted.length, lessThanOrEqualTo(limit));

      final decoded = jsonDecode(fitted) as Map<String, dynamic>;
      final results = decoded['results'] as List<dynamic>;
      expect(results, isNotEmpty);
      expect(results.length, lessThan(50));
      expect((results.first as Map<String, dynamic>)['para_id'], 0);

      final note = decoded['_truncated'] as Map<String, dynamic>;
      expect(note['dropped_items'], greaterThan(0));
      expect(note['original_chars'], data.length);
    });

    test('shortens the longest string while keeping other fields', () {
      final data = jsonEncode({'content': 'y' * 10000, 'id': 1});
      const limit = 500;

      final fitted = ToolResultBudget.fit(data, limit);
      expect(fitted.length, lessThanOrEqualTo(limit));

      final decoded = jsonDecode(fitted) as Map<String, dynamic>;
      expect(decoded['id'], 1);
      expect((decoded['content'] as String).length, lessThan(10000));
      expect(decoded['_truncated'], isA<Map<String, dynamic>>());
    });

    test('keeps array roots valid and within the limit', () {
      final data = jsonEncode(
        List.generate(100, (i) => {'id': i, 'text': 't' * 100}),
      );
      const limit = 1000;

      final fitted = ToolResultBudget.fit(data, limit);
      expect(fitted.length, lessThanOrEqualTo(limit));
      expect(jsonDecode(fitted), isA<List<dynamic>>());
    });

    test('truncates non-JSON text with a marker', () {
      final fitted = ToolResultBudget.fit('z' * 1000, 100);
      expect(fitted.length, lessThanOrEqualTo(100));
      expect(fitted, contains('truncated'));
    });

    test('handles very small limits without throwing', () {
      for (final limit in [1, 10, 50]) {
        final fitted = ToolResultBudget.fit('{"a":"${'b' * 100}"}', limit);
        expect(fitted.length, lessThanOrEqualTo(limit));
      }
    });
  });
}
