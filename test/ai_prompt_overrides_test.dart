import 'dart:convert';

import 'package:epitaka/features/ai_qa/services/ai_api_client.dart';
import 'package:epitaka/features/ai_qa/services/ai_prompt_overrides.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _jsonResponse(Object body, {int status = 200}) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AiPromptOverrides defaults', () {
    test('bundled prompts carry the search-craft rules', () {
      for (final prompt in [
        kAiDefaultToolSystemPrompt,
        kAiSearchSystemPrompt,
      ]) {
        expect(prompt, contains('## Search craft'));
        expect(prompt, contains('kheḷa'));
        expect(prompt, contains('suka/suva'));
        expect(prompt, contains('kapi/makkaṭa/vānara'));
      }
    });

    test('uses bundled prompts when the network fails', () async {
      final overrides = AiPromptOverrides(
        clientFactory: () =>
            MockClient((_) async => throw Exception('offline')),
      );
      await overrides.refresh();
      expect(overrides.toolPrompt(), kAiDefaultToolSystemPrompt);
      expect(overrides.searchPrompt(), kAiSearchSystemPrompt);
      expect(overrides.answerPrompt(orthodoxMode: true), isNull);
      expect(overrides.answerPrompt(orthodoxMode: false), isNull);
    });

    test('keeps bundled prompts on a non-200 response', () async {
      final overrides = AiPromptOverrides(
        clientFactory: () => MockClient(
          (_) async => _jsonResponse({'message': 'nope'}, status: 404),
        ),
      );
      await overrides.refresh();
      expect(overrides.toolPrompt(), kAiDefaultToolSystemPrompt);
      expect(overrides.searchPrompt(), kAiSearchSystemPrompt);
    });

    test('keeps bundled prompts on malformed JSON', () async {
      final overrides = AiPromptOverrides(
        clientFactory: () => MockClient(
          (_) async => http.Response.bytes(utf8.encode('{oops'), 200),
        ),
      );
      await overrides.refresh();
      expect(overrides.toolPrompt(), kAiDefaultToolSystemPrompt);
    });

    test('ignores empty and non-string values', () async {
      final overrides = AiPromptOverrides(
        clientFactory: () => MockClient(
          (_) async =>
              _jsonResponse({'tool_prompt': '   ', 'search_prompt': 42}),
        ),
      );
      await overrides.refresh();
      expect(overrides.toolPrompt(), kAiDefaultToolSystemPrompt);
      expect(overrides.searchPrompt(), kAiSearchSystemPrompt);
    });
  });

  group('AiPromptOverrides refresh', () {
    test('applies remote prompts and caches them', () async {
      const key = 'test_prompts';
      var requests = 0;
      final overrides = AiPromptOverrides(
        prefsKey: key,
        clientFactory: () => MockClient((request) async {
          requests++;
          expect(request.headers['Cache-Control'], 'no-cache');
          return _jsonResponse({
            'tool_prompt': '  remote tool  ',
            'search_prompt': 'remote search',
            'answer_prompt_orthodox': 'orthodox answer',
            'answer_prompt_knowledge': 'knowledge answer',
          });
        }),
      );

      await overrides.refresh();
      expect(requests, 1);
      expect(overrides.toolPrompt(), 'remote tool');
      expect(overrides.searchPrompt(), 'remote search');
      expect(overrides.answerPrompt(orthodoxMode: true), 'orthodox answer');
      expect(overrides.answerPrompt(orthodoxMode: false), 'knowledge answer');

      final prefs = await SharedPreferences.getInstance();
      final cached = jsonDecode(prefs.getString(key)!) as Map<String, dynamic>;
      expect(cached['tool_prompt'], 'remote tool');
      expect(cached['search_prompt'], 'remote search');
    });

    test('fetches at most once per instance', () async {
      var requests = 0;
      final overrides = AiPromptOverrides(
        clientFactory: () => MockClient((_) async {
          requests++;
          return _jsonResponse({'tool_prompt': 'remote'});
        }),
      );
      await overrides.refresh();
      await overrides.refresh();
      expect(requests, 1);
    });

    test('uses cached prompts when the next session is offline', () async {
      const key = 'test_prompts_offline';
      final online = AiPromptOverrides(
        prefsKey: key,
        clientFactory: () => MockClient(
          (_) async => _jsonResponse({'tool_prompt': 'cached tool'}),
        ),
      );
      await online.refresh();

      final offline = AiPromptOverrides(
        prefsKey: key,
        clientFactory: () =>
            MockClient((_) async => throw Exception('offline')),
      );
      await offline.refresh();
      expect(offline.toolPrompt(), 'cached tool');
      expect(offline.searchPrompt(), kAiSearchSystemPrompt);
    });

    test('failed refresh does not overwrite a good cache', () async {
      const key = 'test_prompts_keep';
      final good = AiPromptOverrides(
        prefsKey: key,
        clientFactory: () => MockClient(
          (_) async => _jsonResponse({'tool_prompt': 'good tool'}),
        ),
      );
      await good.refresh();

      final bad = AiPromptOverrides(
        prefsKey: key,
        clientFactory: () => MockClient(
          (_) async => _jsonResponse({'message': 'error'}, status: 500),
        ),
      );
      await bad.refresh();
      expect(bad.toolPrompt(), 'good tool');
    });

    test(
      'answer_prompt is used for both modes when no mode key exists',
      () async {
        final overrides = AiPromptOverrides(
          clientFactory: () => MockClient(
            (_) async => _jsonResponse({'answer_prompt': 'shared'}),
          ),
        );
        await overrides.refresh();
        expect(overrides.answerPrompt(orthodoxMode: true), 'shared');
        expect(overrides.answerPrompt(orthodoxMode: false), 'shared');
      },
    );

    test('ignores corrupt cached JSON', () async {
      SharedPreferences.setMockInitialValues({'test_bad_cache': '{not json'});
      final overrides = AiPromptOverrides(
        prefsKey: 'test_bad_cache',
        clientFactory: () =>
            MockClient((_) async => throw Exception('offline')),
      );
      await overrides.refresh();
      expect(overrides.toolPrompt(), kAiDefaultToolSystemPrompt);
    });
  });
}
