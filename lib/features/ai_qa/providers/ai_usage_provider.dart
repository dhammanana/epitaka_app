/// Riverpod state for the AI usage ledger, refreshed whenever a call is
/// recorded.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/ai_usage.dart';
import '../services/ai_usage_ledger.dart';

class AiUsageNotifier extends StateNotifier<AiUsageTotals> {
  AiUsageNotifier() : super(AiUsageTotals.empty) {
    _subscription = AiUsageLedger.instance.changes.listen((_) => _refresh());
    _refresh();
  }

  StreamSubscription<void>? _subscription;

  Future<void> _refresh() async {
    final totals = await AiUsageLedger.instance.totals();
    if (mounted) state = totals;
  }

  Future<void> reset() async {
    await AiUsageLedger.instance.reset();
    if (mounted) state = AiUsageTotals.empty;
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

final aiUsageProvider = StateNotifierProvider<AiUsageNotifier, AiUsageTotals>(
  (ref) => AiUsageNotifier(),
);
