/// Persistent token/cost ledger for AI calls.
///
/// Usage is recorded from the shared tool loop and the streaming answer path,
/// aggregated per provider, and persisted in SharedPreferences. Prices are
/// approximate published list prices — the UI labels the total as estimated.
library;

import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../shared/models/ai_provider.dart';
import '../models/ai_usage.dart';

class AiPricing {
  /// USD per 1M tokens. Matched by substring against the model id so both
  /// bare ids and OpenRouter's `vendor/model` ids work.
  static const Map<String, ({double input, double output})> _perMillion = {
    'gemini-2.5-flash-lite': (input: 0.10, output: 0.40),
    'gemini-2.5-flash': (input: 0.30, output: 2.50),
    'gemini-2.0-flash-lite': (input: 0.075, output: 0.30),
    'gemini-2.0-flash': (input: 0.10, output: 0.40),
    'gpt-4o-mini': (input: 0.15, output: 0.60),
    'gpt-4o': (input: 2.50, output: 10.00),
    'claude-3-5-haiku': (input: 0.80, output: 4.00),
    'claude-3-5-sonnet': (input: 3.00, output: 15.00),
    'deepseek-chat': (input: 0.27, output: 1.10),
  };

  /// Returns null when the model's price is unknown.
  static double? estimate(String model, int inputTokens, int outputTokens) {
    final id = model.trim().toLowerCase();
    if (id.isEmpty) return null;
    if (id.contains(':free')) return 0;
    for (final entry in _perMillion.entries) {
      if (id.contains(entry.key)) {
        return (inputTokens / 1000000) * entry.value.input +
            (outputTokens / 1000000) * entry.value.output;
      }
    }
    return null;
  }
}

class AiUsageLedger {
  AiUsageLedger({this.prefsKey = 'ai_usage_v1'});

  static final AiUsageLedger instance = AiUsageLedger();

  final String prefsKey;
  AiUsageTotals _totals = AiUsageTotals.empty;
  bool _loaded = false;
  Future<void> _writeChain = Future<void>.value();
  final StreamController<void> _changes = StreamController<void>.broadcast();

  Stream<void> get changes => _changes.stream;

  Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw != null && raw.isNotEmpty) {
        _totals = AiUsageTotals.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      }
    } catch (_) {
      _totals = AiUsageTotals.empty;
    }
  }

  /// Record one API call. Writes are serialised so parallel tool calls cannot
  /// lose an update.
  Future<void> record({
    required AiProvider provider,
    required String model,
    required int inputTokens,
    required int outputTokens,
  }) {
    _writeChain = _writeChain.then((_) async {
      await _ensureLoaded();
      if (inputTokens <= 0 && outputTokens <= 0) return;
      final cost = AiPricing.estimate(model, inputTokens, outputTokens);
      _totals = _totals.add(
        provider: provider,
        inputTokens: inputTokens,
        outputTokens: outputTokens,
        costUsd: cost,
      );
      await _persist();
      _changes.add(null);
    });
    return _writeChain;
  }

  Future<AiUsageTotals> totals() async {
    await _ensureLoaded();
    return _totals;
  }

  Future<void> reset() {
    _writeChain = _writeChain.then((_) async {
      await _ensureLoaded();
      _totals = AiUsageTotals.empty;
      await _persist();
      _changes.add(null);
    });
    return _writeChain;
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, jsonEncode(_totals.toJson()));
    } catch (_) {
      // Ledger persistence is best-effort.
    }
  }
}
