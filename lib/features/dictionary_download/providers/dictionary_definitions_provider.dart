import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../models/downloadable_dictionary.dart';
import '../services/dictionary_db_reader.dart';
import '../services/dictionary_paths.dart';

final dictionaryDbReaderProvider = Provider<DictionaryDbReader>((ref) {
  final reader = DictionaryDbReader();
  ref.onDispose(reader.closeAll);
  return reader;
});

/// Key for a downloaded-dictionary lookup.
class DownloadedDictionaryLookupKey {
  /// The manifest version id (`<languageCode>_<versionKey>`).
  final String dictionaryId;
  final String word;

  const DownloadedDictionaryLookupKey(this.dictionaryId, this.word);

  @override
  bool operator ==(Object other) =>
      other is DownloadedDictionaryLookupKey &&
      other.dictionaryId == dictionaryId &&
      other.word == word;

  @override
  int get hashCode => Object.hash(dictionaryId, word);
}

/// Definitions for a word from one downloaded dictionary.
final downloadedDictionaryDefinitionProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, DownloadedDictionaryLookupKey>((
      ref,
      key,
    ) async {
            final filename = DownloadableDictionaryVersion.filenameForId(
        key.dictionaryId,
      );
      if (filename.isEmpty) return const [];
      final reader = ref.watch(dictionaryDbReaderProvider);
      try {
        final dir = await getDictionaryDirectory();
        final path = p.join(dir.path, filename);
        return reader.definitions(path, key.word);
      } catch (_) {
        return const [];
      }
    });
