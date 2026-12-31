// lib/features/community/services/text_diff.dart
//
// Word-by-word difference between two versions of a translation line.

import 'package:flutter/widgets.dart' show StringCharacters;

enum DiffKind { same, removed, added }

typedef DiffPart = ({DiffKind kind, String text});

/// Scripts written without spaces are compared by letter instead of by word.
final _unspaced = RegExp(
  r'[\u0E00-\u0EFF\u1000-\u109F\u1780-\u17FF\u3040-\u30FF\u3400-\u9FFF]',
);
final _token = RegExp(r'\s+|[\p{L}\p{M}\p{N}]+|.', unicode: true, dotAll: true);

List<String> _split(String text) => [
  for (final m in _token.allMatches(text))
    if (_unspaced.hasMatch(m[0]!)) ...m[0]!.characters else m[0]!,
];

List<DiffPart> diffText(String before, String after) {
  final a = _split(before), b = _split(after);
  var start = 0, end = 0;
  while (start < a.length && start < b.length && a[start] == b[start]) {
    start++;
  }
  while (end < a.length - start &&
      end < b.length - start &&
      a[a.length - 1 - end] == b[b.length - 1 - end]) {
    end++;
  }
  final x = a.sublist(start, a.length - end);
  final y = b.sublist(start, b.length - end);
  final parts = <DiffPart>[];
  void add(DiffKind kind, String text) {
    if (text.isEmpty) return;
    if (parts.isNotEmpty && parts.last.kind == kind) {
      parts[parts.length - 1] = (kind: kind, text: parts.last.text + text);
    } else {
      parts.add((kind: kind, text: text));
    }
  }

  add(DiffKind.same, a.sublist(0, start).join());
  if (x.length * y.length > 400000) {
    add(DiffKind.removed, x.join());
    add(DiffKind.added, y.join());
  } else {
    // Longest common subsequence.
    final len = List.generate(x.length + 1, (_) => List.filled(y.length + 1, 0));
    for (var i = x.length - 1; i >= 0; i--) {
      for (var j = y.length - 1; j >= 0; j--) {
        len[i][j] = x[i] == y[j]
            ? len[i + 1][j + 1] + 1
            : (len[i + 1][j] >= len[i][j + 1] ? len[i + 1][j] : len[i][j + 1]);
      }
    }
    var i = 0, j = 0;
    while (i < x.length || j < y.length) {
      if (i < x.length && j < y.length && x[i] == y[j]) {
        add(DiffKind.same, x[i++]);
        j++;
      } else if (j >= y.length ||
          (i < x.length && len[i + 1][j] >= len[i][j + 1])) {
        add(DiffKind.removed, x[i++]);
      } else {
        add(DiffKind.added, y[j++]);
      }
    }
  }
  add(DiffKind.same, a.sublist(a.length - end).join());
  return parts;
}

/// Stored text as a person edits it (`&amp;` is shown as `&`).
String plainTranslation(String text) => text
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#x27;', "'")
    .replaceAll('&#39;', "'")
    .replaceAll('&amp;', '&');
