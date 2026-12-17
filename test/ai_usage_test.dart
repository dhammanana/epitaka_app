import 'package:epitaka/features/ai_qa/models/ai_usage.dart';
import 'package:epitaka/features/ai_qa/services/ai_usage_ledger.dart';
import 'package:epitaka/features/shared/models/ai_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AiUsageAccumulator', () {
    test('reads Gemini usage metadata', () {
      final usage = AiUsageAccumulator()
        ..addGemini({'promptTokenCount': 120, 'candidatesTokenCount': 45});
      expect(usage.hasTokens, isTrue);
      expect(usage.inputTokens, 120);
      expect(usage.outputTokens, 45);
    });

    test('reads OpenAI usage', () {
      final usage = AiUsageAccumulator()
        ..addOpenAi({'prompt_tokens': 30, 'completion_tokens': 12});
      expect(usage.inputTokens, 30);
      expect(usage.outputTokens, 12);
    });

    test('reads Claude start and delta usage, counting cache tokens', () {
      final usage = AiUsageAccumulator()
        ..addClaudeInput({
          'input_tokens': 10,
          'cache_read_input_tokens': 100,
          'cache_creation_input_tokens': 5,
        })
        ..addClaudeOutput({'output_tokens': 42});
      expect(usage.inputTokens, 115);
      expect(usage.outputTokens, 42);
    });

    test('keeps the largest cumulative value across chunks', () {
      final usage = AiUsageAccumulator()
        ..addOpenAi({'prompt_tokens': 100, 'completion_tokens': 0})
        ..addOpenAi({'prompt_tokens': 100, 'completion_tokens': 8})
        ..addOpenAi({'prompt_tokens': 100, 'completion_tokens': 20})
        ..addOpenAi({'prompt_tokens': 100, 'completion_tokens': 15});
      expect(usage.inputTokens, 100);
      expect(usage.outputTokens, 20);
    });

    test('ignores missing metadata', () {
      final usage = AiUsageAccumulator()
        ..addGemini(null)
        ..addOpenAi(null)
        ..addClaudeInput(null)
        ..addClaudeOutput(null);
      expect(usage.hasTokens, isFalse);
      expect(usage.inputTokens, 0);
      expect(usage.outputTokens, 0);
    });
  });

  group('estimateTokens', () {
    test('returns zero for empty text', () {
      expect(estimateTokens(''), 0);
    });

    test('rounds up four characters per token', () {
      expect(estimateTokens('abcd'), 1);
      expect(estimateTokens('abcde'), 2);
    });
  });

  group('AiPricing', () {
    test('prices known models per million tokens', () {
      expect(
        AiPricing.estimate('gemini-2.5-flash-lite', 1000000, 1000000),
        0.10 + 0.40,
      );
      expect(AiPricing.estimate('openai/gpt-4o-mini', 1000000, 0), 0.15);
      expect(
        AiPricing.estimate('claude-3-5-sonnet-20241022', 0, 1000000),
        15.00,
      );
      expect(
        AiPricing.estimate('deepseek-chat', 1000000, 1000000),
        0.27 + 1.10,
      );
    });

    test('prefers the more specific model id', () {
      expect(AiPricing.estimate('gemini-2.5-flash-lite', 1000000, 0), 0.10);
      expect(AiPricing.estimate('gemini-2.5-flash', 1000000, 0), 0.30);
    });

    test('free variants cost zero', () {
      expect(
        AiPricing.estimate('google/gemini-2.0-flash:free', 12345, 6789),
        0,
      );
    });

    test('unknown models return null', () {
      expect(AiPricing.estimate('some-new-model', 100, 100), isNull);
      expect(AiPricing.estimate('', 100, 100), isNull);
    });
  });

  group('AiUsageTotals', () {
    test('adds calls into total and provider buckets', () {
      var totals = AiUsageTotals.empty;
      totals = totals.add(
        provider: AiProvider.gemini,
        inputTokens: 100,
        outputTokens: 50,
        costUsd: 0.01,
      );
      totals = totals.add(
        provider: AiProvider.gemini,
        inputTokens: 10,
        outputTokens: 5,
        costUsd: 0.001,
      );
      totals = totals.add(
        provider: AiProvider.openai,
        inputTokens: 20,
        outputTokens: 10,
      );
      expect(totals.calls, 3);
      expect(totals.inputTokens, 130);
      expect(totals.outputTokens, 65);
      expect(totals.costUsd, closeTo(0.011, 1e-9));
      expect(totals.byProvider['gemini']!.calls, 2);
      expect(totals.byProvider['gemini']!.inputTokens, 110);
      expect(totals.byProvider['openai']!.calls, 1);
      expect(totals.byProvider['openai']!.costUsd, 0);
    });

    test('round-trips through JSON', () {
      final totals = AiUsageTotals.empty
          .add(
            provider: AiProvider.claude,
            inputTokens: 12,
            outputTokens: 34,
            costUsd: 0.5,
          )
          .add(
            provider: AiProvider.openrouter,
            inputTokens: 5,
            outputTokens: 6,
          );
      final restored = AiUsageTotals.fromJson(totals.toJson());
      expect(restored.calls, 2);
      expect(restored.inputTokens, 17);
      expect(restored.outputTokens, 40);
      expect(restored.costUsd, 0.5);
      expect(restored.byProvider['claude']!.outputTokens, 34);
      expect(restored.byProvider['openrouter']!.calls, 1);
    });

    test('tolerates malformed persisted maps', () {
      final restored = AiUsageTotals.fromJson({
        'input': 'bad',
        'byProvider': {
          'gemini': 'not-a-map',
          'openai': {'input': 3},
        },
      });
      expect(restored.inputTokens, 0);
      expect(restored.byProvider.containsKey('gemini'), isFalse);
      expect(restored.byProvider['openai']!.inputTokens, 3);
    });
  });

  group('AiUsageLedger', () {
    test('records, persists, and reloads totals', () async {
      final ledger = AiUsageLedger();
      await ledger.record(
        provider: AiProvider.gemini,
        model: 'gemini-2.5-flash',
        inputTokens: 1000000,
        outputTokens: 0,
      );
      final totals = await ledger.totals();
      expect(totals.calls, 1);
      expect(totals.inputTokens, 1000000);
      expect(totals.outputTokens, 0);
      expect(totals.costUsd, closeTo(0.30, 1e-9));

      final reloaded = AiUsageLedger();
      final restored = await reloaded.totals();
      expect(restored.calls, 1);
      expect(restored.inputTokens, 1000000);
      expect(restored.costUsd, closeTo(0.30, 1e-9));
    });

    test('serialises concurrent records without losing updates', () async {
      final ledger = AiUsageLedger();
      await Future.wait([
        for (var i = 0; i < 10; i++)
          ledger.record(
            provider: AiProvider.openai,
            model: 'gpt-4o-mini',
            inputTokens: 10,
            outputTokens: 5,
          ),
      ]);
      final totals = await ledger.totals();
      expect(totals.calls, 10);
      expect(totals.inputTokens, 100);
      expect(totals.outputTokens, 50);
    });

    test('skips calls with no tokens', () async {
      final ledger = AiUsageLedger();
      await ledger.record(
        provider: AiProvider.gemini,
        model: 'gemini-2.5-flash',
        inputTokens: 0,
        outputTokens: 0,
      );
      expect((await ledger.totals()).calls, 0);
    });

    test('unknown models are counted but add no cost', () async {
      final ledger = AiUsageLedger();
      await ledger.record(
        provider: AiProvider.openai,
        model: 'mystery-model',
        inputTokens: 500,
        outputTokens: 100,
      );
      final totals = await ledger.totals();
      expect(totals.calls, 1);
      expect(totals.inputTokens, 500);
      expect(totals.costUsd, 0);
    });

    test('reset clears totals and notifies listeners', () async {
      final ledger = AiUsageLedger();
      var notifications = 0;
      final sub = ledger.changes.listen((_) => notifications++);
      await ledger.record(
        provider: AiProvider.deepseek,
        model: 'deepseek-chat',
        inputTokens: 10,
        outputTokens: 10,
      );
      await ledger.reset();
      await Future<void>.delayed(Duration.zero);
      expect((await ledger.totals()).calls, 0);
      expect(notifications, 2);
      await sub.cancel();
    });
  });
}
