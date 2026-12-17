/// Context-budget helpers for AI tool results.
///
/// Hard-truncating a JSON tool result mid-document leaves the model with
/// invalid JSON. [ToolResultBudget.fit] instead drops whole array items and
/// shortens the longest strings until the result fits, keeping the JSON valid
/// and adding a `_truncated` note at the root.
library;

import 'dart:convert';
import 'dart:math' as math;

class ToolResultBudget {
  /// Total characters of tool-result data kept for one AI run (tool loop and
  /// final answer context). About 60k tokens, leaving room for the system
  /// prompt, conversation and answer even on 128k-token models.
  static const int defaultTotalChars = 240000;

  static const int _noteReserve = 220;
  static const int _minStringKeep = 32;

  /// Maximum characters to keep for one result given the remaining batch.
  /// A zero [perResultLimit] means "no per-result cap".
  static int capFor({
    required int remainingBudget,
    required int remainingResults,
    required int perResultLimit,
  }) {
    if (remainingBudget <= 0) return 0;
    final share = remainingBudget ~/ math.max(1, remainingResults);
    return perResultLimit > 0 ? math.min(perResultLimit, share) : share;
  }

  /// Fit [data] into at most [limit] characters.
  ///
  /// JSON objects/arrays are shrunk structurally (whole items or tail of the
  /// longest strings are removed) so the model still receives valid JSON.
  /// Non-JSON data is truncated with a marker.
  static String fit(String data, int limit) {
    if (limit <= 0) {
      return '{"_truncated":true,"note":"Tool result budget exhausted. '
          'Answer from the results already collected."}';
    }
    if (data.length <= limit) return data;

    dynamic decoded;
    try {
      decoded = jsonDecode(data);
    } catch (_) {
      return _truncateText(data, limit);
    }
    if (decoded is! Map && decoded is! List) {
      return _truncateText(data, limit);
    }

    final rootMap = decoded is Map ? decoded : null;
    final softLimit = rootMap != null
        ? math.max(1, limit - _noteReserve)
        : limit;

    var dropped = 0;
    var json = jsonEncode(decoded);
    var guard = 0;
    while (json.length > softLimit && guard++ < 512) {
      final best = _Largest.find(decoded);
      final removed = _shrink(best);
      if (removed == null) break;
      dropped += removed;
      json = jsonEncode(decoded);
    }

    if (rootMap != null) {
      rootMap['_truncated'] = {
        'dropped_items': dropped,
        'original_chars': data.length,
        'note': 'Content trimmed to fit the context budget. '
            'Use the tools again for more detail.',
      };
      json = jsonEncode(decoded);
    }

    guard = 0;
    while (json.length > limit && guard++ < 512) {
      final best = _Largest.find(decoded);
      final removed = _shrink(best);
      if (removed == null) break;
      dropped += removed;
      json = jsonEncode(decoded);
    }

    if (json.length <= limit) return json;
    return _truncateText(json, limit);
  }

  static String _truncateText(String data, int limit) {
    if (limit <= 0) return '';
    if (data.length <= limit) return data;
    const marker = '\n... (truncated to fit context budget)';
    if (limit <= marker.length + 16) return data.substring(0, limit);
    return '${data.substring(0, limit - marker.length)}$marker';
  }

  /// Returns the number of array items dropped, or null when nothing more
  /// can be shrunk.
  static int? _shrink(_Largest best) {
    final list = best.list;
    final text = best.string;
    final hasList = list != null && list.isNotEmpty;
    final hasString = text != null && text.length > _minStringKeep;
    if (!hasList && !hasString) return null;

    if (hasList && (!hasString || best.listSize >= best.stringSize)) {
      final list = best.list!;
      final remove = math.max(1, list.length ~/ 2);
      final start = math.max(0, list.length - remove);
      final removed = list.length - start;
      list.removeRange(start, list.length);
      return removed;
    }

    if (hasString) {
      final keep = math.max(_minStringKeep, text.length ~/ 2);
      final cut = '${text.substring(0, math.min(keep, text.length))}…';
      if (best.stringMap != null) {
        best.stringMap![best.stringMapKey] = cut;
      } else if (best.stringList != null && best.stringIndex >= 0) {
        best.stringList![best.stringIndex] = cut;
      } else {
        return null;
      }
      return 0;
    }
    return null;
  }
}

/// Largest shrinkable list and longest string in a decoded JSON structure.
class _Largest {
  List<dynamic>? list;
  int listSize = -1;

  String? string;
  int stringSize = -1;
  Map<dynamic, dynamic>? stringMap;
  dynamic stringMapKey;
  List<dynamic>? stringList;
  int stringIndex = -1;

  static _Largest find(dynamic root) {
    final best = _Largest();
    if (root is List) best._trackList(root);
    best._visit(root);
    return best;
  }

  void _visit(dynamic node) {
    if (node is Map) {
      node.forEach((key, value) {
        if (value is String) {
          _trackString(value, map: node, mapKey: key);
        } else if (value is List) {
          _trackList(value);
          _visit(value);
        } else if (value is Map) {
          _visit(value);
        }
      });
    } else if (node is List) {
      for (var i = 0; i < node.length; i++) {
        final item = node[i];
        if (item is String) {
          _trackString(item, list: node, index: i);
        } else if (item is List) {
          _trackList(item);
          _visit(item);
        } else if (item is Map) {
          _visit(item);
        }
      }
    }
  }

  void _trackList(List<dynamic> value) {
    if (value.isEmpty) return;
    final size = jsonEncode(value).length;
    if (size > listSize) {
      listSize = size;
      list = value;
    }
  }

  void _trackString(
    String value, {
    Map<dynamic, dynamic>? map,
    dynamic mapKey,
    List<dynamic>? list,
    int index = -1,
  }) {
    if (value.length <= stringSize) return;
    stringSize = value.length;
    string = value;
    stringMap = map;
    stringMapKey = mapKey;
    stringList = list;
    stringIndex = index;
  }
}
