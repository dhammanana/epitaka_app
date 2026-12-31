import 'dart:convert';

import 'package:epitaka/features/community/services/suggestion_service.dart';
import 'package:epitaka/features/community/services/text_diff.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _suggestion = Suggestion(
  lang: 'en',
  bookId: 'D-i',
  paraId: 5,
  lineId: 2,
  seen: 'Thus I heard',
  text: 'Thus have I heard',
  reason: 'term',
);

void main() {
  late List<http.Request> requests;
  late Future<http.Response> Function() answer;
  String? user;

  SuggestionService service() => SuggestionService(
    client: MockClient((request) {
      requests.add(request);
      return answer();
    }),
    userId: () => user,
    token: () async => 'token',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    requests = [];
    user = 'me';
    answer = () async => http.Response('{}', 201);
  });

  test('sends the line, both texts and the account', () async {
    final result = await service().send(_suggestion);
    expect(result.outcome, SendOutcome.sent);
    final body = jsonDecode(requests.single.body) as Map;
    expect(body['source'], 'app');
    expect(body['book_id'], 'D-i');
    expect(body['seen_translation'], 'Thus I heard');
    expect(body['suggested_translation'], 'Thus have I heard');
    expect(requests.single.headers['Authorization'], 'Bearer token');
  });

  test('without a network it waits, and is sent once later', () async {
    final s = service();
    answer = () => throw http.ClientException('offline');
    expect((await s.send(_suggestion)).outcome, SendOutcome.queued);
    expect(await s.waiting(), 1);

    await s.flush();
    expect(await s.waiting(), 1, reason: 'still offline');

    answer = () async => http.Response('{}', 201);
    requests.clear();
    await Future.wait([s.flush(), s.flush()]);
    expect(await s.waiting(), 0);
    expect(requests, hasLength(1));
  });

  test('another account does not send what waits', () async {
    final s = service();
    answer = () => throw http.ClientException('offline');
    await s.send(_suggestion);
    answer = () async => http.Response('{}', 201);
    requests.clear();
    user = 'somebody else';
    await s.flush();
    expect(requests, isEmpty);
    expect(await s.waiting(), 1);
  });

  test('a refusal is final and says why', () async {
    final s = service();
    answer = () async => http.Response('{"error": "Sentence not found"}', 400);
    final result = await s.send(_suggestion);
    expect(result.outcome, SendOutcome.refused);
    expect(result.message, 'Sentence not found');
    expect(await s.waiting(), 0);
  });

  test('a busy server keeps it; signed out asks to sign in', () async {
    final s = service();
    answer = () async => http.Response('', 503);
    expect((await s.send(_suggestion)).outcome, SendOutcome.queued);
    user = null;
    expect((await s.send(_suggestion)).outcome, SendOutcome.signInNeeded);
  });

  test('diff marks the changed words and keeps both texts whole', () {
    final parts = diffText('Thus I heard it.', 'Thus have I heard.');
    expect(
      parts.where((p) => p.kind != DiffKind.added).map((p) => p.text).join(),
      'Thus I heard it.',
    );
    expect(
      parts.where((p) => p.kind != DiffKind.removed).map((p) => p.text).join(),
      'Thus have I heard.',
    );
    expect(parts.where((p) => p.kind == DiffKind.added).single.text.trim(), 'have');
  });

  test('diff works in a script without spaces', () {
    final parts = diffText('ข้าพเจ้าได้ฟัง', 'ข้าพเจ้าเคยได้ฟัง');
    expect(parts.first.kind, DiffKind.same);
    expect(parts.where((p) => p.kind == DiffKind.removed), isEmpty);
  });
}
