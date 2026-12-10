// Regression test for the tool loop's provider conversation conversion.
//
// DeepSeek (like OpenAI/OpenRouter) previously received only the tool name
// `[Tool result: search_tipitaka]` with the result body stripped, so later
// search rounds could not see what the previous round returned.
library;

import 'package:epitaka/features/ai_qa/services/ai_api_client.dart';
import 'package:epitaka/features/shared/models/ai_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final conversation = <Map<String, dynamic>>[
    {
      'role': 'user',
      'parts': [
        {'text': 'what is dāna?'},
      ],
    },
    {
      'role': 'model',
      'parts': [
        {
          'functionCall': {
            'name': 'search_tipitaka_batch',
            'args': {
              'queries': ['dān', 'giving'],
            },
          },
        },
      ],
    },
    {
      'role': 'user',
      'parts': [
        {
          'functionResponse': {
            'name': 'search_tipitaka_batch',
            'response': {
              'content': '[{"book_id":"dn1","para_id":3}]',
            },
          },
        },
      ],
    },
  ];

  Map<String, dynamic> payloadFor(AiProvider provider) =>
      AiApiClient.buildToolPayload(
        provider: provider,
        systemPrompt: 'system',
        conversation: conversation,
        toolDeclarations: const [],
      );

  test('OpenAI-compatible providers keep the tool result body', () {
    for (final provider in [
      AiProvider.openai,
      AiProvider.openrouter,
      AiProvider.deepseek,
    ]) {
      final payload = payloadFor(provider);
      final messages = payload['messages'] as List<dynamic>;
      final toolMessage = messages.firstWhere(
        (m) =>
            (m['content'] as String).contains('[Tool result: search_tipitaka'),
      );
      expect(
        toolMessage['content'],
        contains('[{"book_id":"dn1","para_id":3}]'),
        reason: '$provider must send the search results back to the model',
      );
    }
  });

  test('Claude and Gemini keep the tool result body', () {
    final claude = payloadFor(AiProvider.claude);
    expect(
      (claude['messages'] as List<dynamic>).any(
        (m) => (m['content'] as String).contains('[{"book_id":"dn1","para_id":3}]'),
      ),
      isTrue,
    );

    final gemini = payloadFor(AiProvider.gemini);
    expect(
      gemini['contents'],
      equals(conversation),
    );
  });
}
