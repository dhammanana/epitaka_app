/// Token/cost accounting shared by the Vīmaṃsā and Gavesanā AI pipelines.
library;

import '../../shared/models/ai_provider.dart';

/// One provider's share of the usage ledger.
class AiUsageBucket {
  final int inputTokens;
  final int outputTokens;
  final double costUsd;
  final int calls;

  const AiUsageBucket({
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.costUsd = 0,
    this.calls = 0,
  });

  AiUsageBucket add({
    required int inputTokens,
    required int outputTokens,
    double? costUsd,
  }) => AiUsageBucket(
    inputTokens: this.inputTokens + inputTokens,
    outputTokens: this.outputTokens + outputTokens,
    costUsd: this.costUsd + (costUsd ?? 0),
    calls: calls + 1,
  );

  Map<String, dynamic> toJson() => {
    'input': inputTokens,
    'output': outputTokens,
    'costUsd': costUsd,
    'calls': calls,
  };

  factory AiUsageBucket.fromJson(Map<String, dynamic> json) => AiUsageBucket(
    inputTokens: _intOr(json['input']),
    outputTokens: _intOr(json['output']),
    costUsd: _doubleOr(json['costUsd']),
    calls: _intOr(json['calls']),
  );
}

/// Aggregate usage across all recorded AI calls.
class AiUsageTotals {
  final int inputTokens;
  final int outputTokens;
  final double costUsd;
  final int calls;
  final Map<String, AiUsageBucket> byProvider;

  const AiUsageTotals({
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.costUsd = 0,
    this.calls = 0,
    this.byProvider = const {},
  });

  static const empty = AiUsageTotals();

  AiUsageTotals add({
    required AiProvider provider,
    required int inputTokens,
    required int outputTokens,
    double? costUsd,
  }) {
    final key = provider.name;
    final providers = Map<String, AiUsageBucket>.from(byProvider);
    providers[key] = (providers[key] ?? const AiUsageBucket()).add(
      inputTokens: inputTokens,
      outputTokens: outputTokens,
      costUsd: costUsd,
    );
    return AiUsageTotals(
      inputTokens: this.inputTokens + inputTokens,
      outputTokens: this.outputTokens + outputTokens,
      costUsd: this.costUsd + (costUsd ?? 0),
      calls: calls + 1,
      byProvider: providers,
    );
  }

  Map<String, dynamic> toJson() => {
    'input': inputTokens,
    'output': outputTokens,
    'costUsd': costUsd,
    'calls': calls,
    'byProvider': {
      for (final entry in byProvider.entries) entry.key: entry.value.toJson(),
    },
  };

  factory AiUsageTotals.fromJson(Map<String, dynamic> json) {
    final rawProviders = json['byProvider'];
    final providers = <String, AiUsageBucket>{};
    if (rawProviders is Map) {
      rawProviders.forEach((key, value) {
        if (value is Map) {
          providers[key.toString()] = AiUsageBucket.fromJson(
            value.cast<String, dynamic>(),
          );
        }
      });
    }
    return AiUsageTotals(
      inputTokens: _intOr(json['input']),
      outputTokens: _intOr(json['output']),
      costUsd: _doubleOr(json['costUsd']),
      calls: _intOr(json['calls']),
      byProvider: providers,
    );
  }
}

/// Collects token counts from one API response or stream.
///
/// Providers report cumulative totals, so the accumulator keeps the largest
/// value seen instead of summing chunks.
class AiUsageAccumulator {
  int inputTokens = 0;
  int outputTokens = 0;

  bool get hasTokens => inputTokens > 0 || outputTokens > 0;

  void addGemini(Map<String, dynamic>? metadata) {
    if (metadata == null) return;
    _bump(
      input: (metadata['promptTokenCount'] as num?)?.toInt(),
      output: (metadata['candidatesTokenCount'] as num?)?.toInt(),
    );
  }

  void addOpenAi(Map<String, dynamic>? usage) {
    if (usage == null) return;
    _bump(
      input: (usage['prompt_tokens'] as num?)?.toInt(),
      output: (usage['completion_tokens'] as num?)?.toInt(),
    );
  }

  void addClaudeInput(Map<String, dynamic>? usage) {
    if (usage == null) return;
    final input = (usage['input_tokens'] as num?)?.toInt() ?? 0;
    final cacheRead = (usage['cache_read_input_tokens'] as num?)?.toInt() ?? 0;
    final cacheWrite =
        (usage['cache_creation_input_tokens'] as num?)?.toInt() ?? 0;
    _bump(input: input + cacheRead + cacheWrite);
  }

  void addClaudeOutput(Map<String, dynamic>? usage) {
    if (usage == null) return;
    _bump(output: (usage['output_tokens'] as num?)?.toInt());
  }

  void _bump({int? input, int? output}) {
    if (input != null && input > inputTokens) inputTokens = input;
    if (output != null && output > outputTokens) outputTokens = output;
  }
}

/// Rough token estimate for responses that do not report usage.
int estimateTokens(String text) {
  if (text.isEmpty) return 0;
  return (text.length / 4).ceil();
}

int _intOr(dynamic value) => value is num ? value.toInt() : 0;
double _doubleOr(dynamic value) => value is num ? value.toDouble() : 0;
