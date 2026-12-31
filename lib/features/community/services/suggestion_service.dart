// lib/features/community/services/suggestion_service.dart
//
// Sends corrections of a translation line to epitaka.org, where they are
// reviewed. A suggestion written offline waits on the device and is sent the
// next time the app is online (start-up, return to the app, next suggestion).

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import '../../outline/services/study_guide_fetcher.dart'
    show kEpitakaWebBaseUrl;

/// Reason codes of the server, with their English label (a localization key).
const Map<String, String> kSuggestionReasons = {
  'meaning': 'Wrong meaning',
  'term': 'Better term',
  'typo': 'Typo or grammar',
  'missing': 'Missing text',
  'other': 'Other',
};

@immutable
class Suggestion {
  final String lang;
  final String bookId;
  final int paraId;
  final int lineId;

  /// The text the reader saw; the downloaded translation may be an old one.
  final String seen;
  final String text;
  final String reason;
  final String note;

  const Suggestion({
    required this.lang,
    required this.bookId,
    required this.paraId,
    required this.lineId,
    required this.seen,
    required this.text,
    this.reason = '',
    this.note = '',
  });

  Map<String, dynamic> toJson() => {
    'source': 'app',
    'lang': lang,
    'book_id': bookId,
    'para_id': paraId,
    'line_id': lineId,
    'seen_translation': seen,
    'suggested_translation': text,
    'reason': reason,
    'note': note,
  };
}

enum SendOutcome {
  sent,

  /// Kept on the device until the server can be reached.
  queued,

  /// The server refused it for good; see [SendResult.message].
  refused,

  signInNeeded,
}

class SendResult {
  final SendOutcome outcome;
  final String? message;

  const SendResult(this.outcome, [this.message]);
}

class SuggestionService {
  SuggestionService({
    http.Client? client,
    String? Function()? userId,
    Future<String?> Function()? token,
  }) : _client = client ?? http.Client(),
       _userId = userId ?? _currentUserId,
       _token = token ?? _currentToken;

  static final SuggestionService instance = SuggestionService();

  static const _queueKey = 'community_suggestion_queue';
  static const _maxQueue = 200;
  static const _timeout = Duration(seconds: 15);

  final http.Client _client;
  final String? Function() _userId;
  final Future<String?> Function() _token;
  Future<void>? _flushing;

  static String? _currentUserId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _currentToken() async {
    try {
      final auth = Supabase.instance.client.auth;
      if (auth.currentSession?.isExpired ?? false) await auth.refreshSession();
      return auth.currentSession?.accessToken;
    } catch (_) {
      return null; // offline: the token cannot be renewed now
    }
  }

  Future<SendResult> send(Suggestion suggestion) async {
    final user = _userId();
    if (user == null) return const SendResult(SendOutcome.signInNeeded);
    final result = await _post(suggestion.toJson());
    if (result.outcome == SendOutcome.queued) {
      final queue = await _load()
        ..add({'user': user, 'body': suggestion.toJson()});
      if (queue.length > _maxQueue) {
        queue.removeRange(0, queue.length - _maxQueue);
      }
      await _save(queue);
    } else {
      unawaited(flush());
    }
    return result;
  }

  /// Send what waits for the signed-in reader. Safe to call at any time.
  Future<void> flush() =>
      _flushing ??= _flush().whenComplete(() => _flushing = null);

  Future<void> _flush() async {
    final user = _userId();
    if (user == null) return;
    for (final item in await _load()) {
      if (item['user'] != user) continue;
      final result = await _post(
        Map<String, dynamic>.from(item['body'] as Map),
      );
      if (result.outcome == SendOutcome.queued ||
          result.outcome == SendOutcome.signInNeeded) {
        return;
      }
      // Read again: a new suggestion may have been queued meanwhile.
      final wanted = jsonEncode(item);
      final queue = await _load();
      final at = queue.indexWhere((e) => jsonEncode(e) == wanted);
      if (at >= 0) await _save(queue..removeAt(at));
    }
  }

  Future<int> waiting() async => (await _load()).length;

  /// Forget what waits for this reader (account deleted).
  Future<void> forget(String user) async =>
      _save((await _load())..removeWhere((e) => e['user'] == user));

  Future<SendResult> _post(Map<String, dynamic> body) async {
    final token = await _token();
    if (token == null) return const SendResult(SendOutcome.queued);
    try {
      final res = await _client
          .post(
            Uri.parse('$kEpitakaWebBaseUrl/api/translation-suggestions'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(body),
          )
          .timeout(_timeout);
      final code = res.statusCode;
      if (code >= 200 && code < 300) return const SendResult(SendOutcome.sent);
      if (code == 401) return const SendResult(SendOutcome.signInNeeded);
      if (code == 429 || code >= 500) {
        return const SendResult(SendOutcome.queued);
      }
      return SendResult(SendOutcome.refused, _errorOf(res));
    } catch (e) {
      debugPrint('[SUGGEST] not sent: $e');
      return const SendResult(SendOutcome.queued);
    }
  }

  static String? _errorOf(http.Response res) {
    try {
      return (jsonDecode(utf8.decode(res.bodyBytes)) as Map)['error']
          as String?;
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      return [
        for (final e in jsonDecode(prefs.getString(_queueKey) ?? '[]') as List)
          Map<String, dynamic>.from(e as Map),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _save(List<Map<String, dynamic>> queue) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_queueKey, jsonEncode(queue));
  }

  /// Delete the reader's data on the website (before the account itself).
  Future<void> deleteWebsiteAccount() async {
    final res = await _client
        .delete(
          Uri.parse('$kEpitakaWebBaseUrl/api/auth/account'),
          headers: {'Authorization': 'Bearer ${await _token()}'},
        )
        .timeout(_timeout);
    if (res.statusCode != 200) {
      throw http.ClientException('Status ${res.statusCode}');
    }
  }
}
