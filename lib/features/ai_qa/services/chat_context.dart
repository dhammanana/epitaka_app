/// How much of the previous answer the answer model sees. The planner chose
/// 3,000 characters: enough for "explain the second sutta", and a bound on a
/// chat that can run to 50 questions.
const int kAnswerChatContextMaxChars = 3000;

/// The earlier part of a chat, as context for the answer step, which gets
/// only the newest question and the tool results. Without it a follow-up such
/// as "search again with other Pāli forms" reaches the answer model with no
/// topic.
///
/// [history] holds the stored messages in order, roles `user` and
/// `assistant`. A last `user` entry equal to [currentQuestion] is the question
/// being answered, so it is not listed. Returns `''` when the chat has no
/// earlier question and no earlier answer.
String buildChatContextBlock({
  required List<({String role, String content})> history,
  required String currentQuestion,
}) {
  final entries = [...history];
  if (entries.isNotEmpty &&
      entries.last.role == 'user' &&
      entries.last.content.trim() == currentQuestion.trim()) {
    entries.removeLast();
  }

  final questions = [
    for (final e in entries)
      if (e.role == 'user' && e.content.trim().isNotEmpty) e.content.trim(),
  ];

  String? answer;
  for (final e in entries.reversed) {
    if (e.role != 'user' && e.content.trim().isNotEmpty) {
      answer = e.content.trim();
      break;
    }
  }

  if (questions.isEmpty && answer == null) return '';

  final buffer = StringBuffer(
    'EARLIER IN THIS CHAT (context only — answer the new question below '
    'from the tool results):',
  );
  if (questions.isNotEmpty) {
    buffer.write('\nEarlier questions:');
    for (var i = 0; i < questions.length; i++) {
      buffer.write('\n${i + 1}. ${questions[i]}');
    }
  }
  if (answer != null) {
    var cut = answer;
    if (answer.length > kAnswerChatContextMaxChars) {
      var end = kAnswerChatContextMaxChars;
      // Never end on the first half of a surrogate pair (an emoji).
      final last = answer.codeUnitAt(end - 1);
      if (last >= 0xD800 && last <= 0xDBFF) end--;
      cut = '${answer.substring(0, end)}… [cut]';
    }
    buffer.write('\n\nPrevious answer:\n$cut');
  }
  return buffer.toString();
}
