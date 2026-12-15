import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

/// Checks a freshly extracted dictionary database before it replaces the old
/// one. Throws [FormatException] with a readable message when the file is not
/// a dictionary database this build can read.
Future<void> verifyDictionaryDb(File db) async {
  if (!await db.exists() || await db.length() == 0) {
    throw const FormatException('The dictionary file is empty (0 bytes)');
  }
  final Database sqlite;
  try {
    sqlite = sqlite3.open(db.path);
  } on SqliteException catch (e) {
    throw FormatException(
      'The downloaded dictionary cannot be read: ${e.message}',
    );
  }
  try {
    final table = sqlite.select(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'dictionary'",
    );
    if (table.isEmpty) {
      throw const FormatException(
        'The downloaded file is not a dictionary database (no "dictionary" table).',
      );
    }
    final columns = sqlite.select('PRAGMA table_info(dictionary)');
    final names = {
      for (final r in columns) (r['name'] as String?)?.toLowerCase(),
    };
    if (!names.contains('word') || !names.contains('definition')) {
      throw const FormatException(
        'The dictionary table must have "word" and "definition" columns.',
      );
    }
    final any = sqlite.select('SELECT 1 FROM dictionary LIMIT 1');
    if (any.isEmpty) {
      throw const FormatException('The dictionary has no entries.');
    }
  } on SqliteException catch (e) {
    throw FormatException(
      'The downloaded dictionary cannot be read: ${e.message}',
    );
  } finally {
    sqlite.dispose();
  }
}
