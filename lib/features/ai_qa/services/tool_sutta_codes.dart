/// Visits every map inside [node] with the `(book_id, paragraph)` key it
/// points at, or null when it points at no paragraph. A map without its own
/// `book_id` takes the nearest enclosing one, so the paragraphs of a range
/// result (`book_id` on the result, only `para_id` on each paragraph) each
/// get their own key. `para_id` wins over `para_start`, and a value of 0 or
/// less counts as missing.
void _walkParagraphs(
  Object? node,
  String? inheritedBook,
  void Function(Map<dynamic, dynamic> map, (String, int)? key, String? field)
  visit,
) {
  if (node is Map) {
    final own = node['book_id'];
    final bookId = own is String && own.isNotEmpty ? own : inheritedBook;
    (String, int)? key;
    String? keyField;
    if (bookId != null) {
      for (final field in const ['para_id', 'para_start']) {
        final value = node[field];
        if (value is num && value.toInt() > 0) {
          key = (bookId, value.toInt());
          keyField = field;
          break;
        }
      }
    }
    visit(node, key, keyField);
    for (final child in node.values) {
      _walkParagraphs(child, bookId, visit);
    }
  } else if (node is List) {
    for (final child in node) {
      _walkParagraphs(child, inheritedBook, visit);
    }
  }
}

/// Every distinct `(book_id, paragraph)` that an object inside [json] points
/// at, however deep it sits in maps and lists.
Set<(String, int)> collectParagraphKeys(Object? json) {
  final keys = <(String, int)>{};
  _walkParagraphs(json, null, (map, key, field) {
    if (key != null) keys.add(key);
  });
  return keys;
}

/// Sets `sutta_code` on every object of [json] whose key is in [codes]. An
/// object that already has the field keeps it, and a key with no code gets no
/// field at all.
void applySuttaCodes(Object? json, Map<(String, int), String> codes) {
  _walkParagraphs(json, null, (map, key, field) {
    final code = key == null ? null : codes[key];
    if (code == null || map.containsKey('sutta_code')) return;
    // Placed right after the paragraph key: a tool result that is cut at a
    // length limit loses its tail, and the code should be the last thing to go.
    final entries = map.entries.toList();
    map.clear();
    for (final entry in entries) {
      map[entry.key] = entry.value;
      if (entry.key == field) map['sutta_code'] = code;
    }
  });
}
