import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

/// Opens downloaded dictionary SQLite files on demand and caches the handles.
///
/// Handles are closed before a download replaces the file and on delete, so a
/// replaced database is always read from the new file (and Windows can rename
/// it).
class DictionaryDbReader {
  final Map<String, Database> _open = {};

  Database _handle(String path) {
    final existing = _open[path];
    if (existing != null) return existing;
    final db = sqlite3.open(path, mode: OpenMode.readOnly);
    _open[path] = db;
    return db;
  }

  /// Definitions for [word] from the database at [path]. Returns [] when the
  /// file or the `dictionary` table cannot be read.
  List<Map<String, dynamic>> definitions(String path, String word) {
    if (!File(path).existsSync()) return const [];
    try {
      final db = _handle(path);
      final rows = db.select(
        'SELECT definition FROM dictionary WHERE word = ? LIMIT 5',
        [word.toLowerCase()],
      );
      return [
        for (final r in rows) {'definition': r['definition'] as String? ?? ''},
      ];
    } catch (_) {
      close(path);
      return const [];
    }
  }

  /// Closes the handle for [path], if one is open.
  void close(String path) {
    final db = _open.remove(path);
    if (db == null) return;
    try {
      db.dispose();
    } catch (_) {}
  }

  /// Closes every open handle.
  void closeAll() {
    for (final db in _open.values) {
      try {
        db.dispose();
      } catch (_) {}
    }
    _open.clear();
  }
}
