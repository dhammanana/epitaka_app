/// Remote overrides for the AI system prompts.
///
/// A small JSON bundle published with the app repo can replace the bundled
/// prompts without shipping a release. The last good bundle is cached in
/// SharedPreferences and fetched at most once per app session; on any failure
/// the bundled constants are used.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'ai_api_client.dart';

/// Raw JSON bundle with optional keys:
/// `tool_prompt`, `search_prompt`, `answer_prompt_orthodox`,
/// `answer_prompt_knowledge`, and `answer_prompt` (fallback for both modes).
const String kAiPromptOverridesUrl =
    'https://raw.githubusercontent.com/dhammanana/epitaka_app/refs/heads/main/assets/prompts/prompts.json';

class AiPromptOverrides {
  AiPromptOverrides({
    http.Client Function()? clientFactory,
    this.url = kAiPromptOverridesUrl,
    this.prefsKey = 'ai_prompt_overrides_v1',
    this.timeout = const Duration(seconds: 4),
  }) : _clientFactory = clientFactory ?? http.Client.new;

  static final AiPromptOverrides instance = AiPromptOverrides();

  final String url;
  final String prefsKey;
  final Duration timeout;
  final http.Client Function() _clientFactory;

  Map<String, String> _values = const {};
  bool _cacheLoaded = false;
  Future<void>? _refreshFuture;

  Future<void> _loadCache() async {
    if (_cacheLoaded) return;
    _cacheLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final loaded = <String, String>{};
      decoded.forEach((key, value) {
        if (key is String &&
            value is String &&
            key.trim().isNotEmpty &&
            value.trim().isNotEmpty) {
          loaded[key] = value.trim();
        }
      });
      if (loaded.isNotEmpty) _values = loaded;
    } catch (_) {
      _values = const {};
    }
  }

  /// Load cached overrides, then refresh from the network once per session.
  /// Never throws.
  Future<void> refresh() async {
    await _loadCache();
    _refreshFuture ??= _fetch();
    await _refreshFuture;
  }

  Future<void> _fetch() async {
    final client = _clientFactory();
    try {
      final response = await client
          .get(Uri.parse(url), headers: {'Cache-Control': 'no-cache'})
          .timeout(timeout);
      if (response.statusCode != 200) return;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map) return;
      final next = <String, String>{};
      decoded.forEach((key, value) {
        if (key is String &&
            value is String &&
            key.trim().isNotEmpty &&
            value.trim().isNotEmpty) {
          next[key.trim()] = value.trim();
        }
      });
      if (next.isEmpty) return;
      _values = {..._values, ...next};
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, jsonEncode(_values));
    } catch (_) {
      // Keep cached or bundled prompts.
    } finally {
      client.close();
    }
  }

  String toolPrompt() => _values['tool_prompt'] ?? kAiDefaultToolSystemPrompt;

  String searchPrompt() => _values['search_prompt'] ?? kAiSearchSystemPrompt;

  String? answerPrompt({required bool orthodoxMode}) =>
      _values[orthodoxMode
          ? 'answer_prompt_orthodox'
          : 'answer_prompt_knowledge'] ??
      _values['answer_prompt'];
}
