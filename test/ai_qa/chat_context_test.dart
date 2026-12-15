import 'package:epitaka/features/ai_qa/services/chat_context.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Msg = ({String role, String content});

_Msg _user(String text) => (role: 'user', content: text);
_Msg _bot(String text) => (role: 'assistant', content: text);

void main() {
  test('no history gives an empty block', () {
    expect(buildChatContextBlock(history: [], currentQuestion: 'q'), '');
  });

  test('a history that is only the current question gives an empty block', () {
    expect(
      buildChatContextBlock(history: [_user(' q ')], currentQuestion: 'q'),
      '',
    );
  });

  test('earlier questions are listed in order, with the answer', () {
    final block = buildChatContextBlock(
      history: [
        _user('first question'),
        _bot('first answer'),
        _user('second question'),
        _bot('second answer'),
        _user('current question'),
      ],
      currentQuestion: 'current question',
    );
    expect(block, startsWith('EARLIER IN THIS CHAT'));
    expect(
      block.indexOf('1. first question'),
      lessThan(block.indexOf('2. second question')),
    );
    expect(block, contains('Previous answer:\nsecond answer'));
    expect(block, isNot(contains('current question')));
  });

  test('an empty assistant placeholder is skipped for the previous answer', () {
    final block = buildChatContextBlock(
      history: [
        _user('q1'),
        _bot('real answer'),
        _user('q2'),
        _bot(''),
        _user('current'),
      ],
      currentQuestion: 'current',
    );
    expect(block, contains('Previous answer:\nreal answer'));
  });

  test('only the last of two earlier answers appears', () {
    final block = buildChatContextBlock(
      history: [
        _user('q1'),
        _bot('old answer'),
        _user('q2'),
        _bot('new answer'),
        _user('current'),
      ],
      currentQuestion: 'current',
    );
    expect(block, contains('new answer'));
    expect(block, isNot(contains('old answer')));
  });

  test('an answer longer than the limit is cut and marked', () {
    final long = 'a' * (kAnswerChatContextMaxChars + 50);
    final block = buildChatContextBlock(
      history: [_user('q1'), _bot(long), _user('current')],
      currentQuestion: 'current',
    );
    expect(
      block,
      endsWith('${'a' * kAnswerChatContextMaxChars}… [cut]'),
    );
    expect(block, isNot(contains('a' * (kAnswerChatContextMaxChars + 1))));
  });

  test('a cut never leaves half of an emoji at the end', () {
    final text = '${'a' * (kAnswerChatContextMaxChars - 1)}😀 tail';
    final block = buildChatContextBlock(
      history: [_user('q1'), _bot(text), _user('current')],
      currentQuestion: 'current',
    );
    expect(
      block,
      endsWith('${'a' * (kAnswerChatContextMaxChars - 1)}… [cut]'),
    );
  });

  test('an answer exactly at the limit is not cut', () {
    final exact = 'a' * kAnswerChatContextMaxChars;
    final block = buildChatContextBlock(
      history: [_user('q1'), _bot(exact), _user('current')],
      currentQuestion: 'current',
    );
    expect(block, endsWith('\n$exact'));
    expect(block, isNot(contains('[cut]')));
  });

  test('a last user entry that differs from the question stays listed', () {
    final block = buildChatContextBlock(
      history: [_user('q1'), _bot('a1'), _user('unsaved other text')],
      currentQuestion: 'current',
    );
    expect(block, contains('2. unsaved other text'));
  });
}
