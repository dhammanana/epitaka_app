import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../core/utils/database_initializer.dart';

/// Folder holding downloaded dictionary databases and their partial zips.
/// Kept separate from the translation/core databases so the two stores never
/// collide.
Future<Directory> getDictionaryDirectory({bool create = false}) async {
  final base = await getDatabaseDirectory();
  final dir = Directory(p.join(base.path, 'dictionaries'));
  if (create && !await dir.exists()) await dir.create(recursive: true);
  return dir;
}
