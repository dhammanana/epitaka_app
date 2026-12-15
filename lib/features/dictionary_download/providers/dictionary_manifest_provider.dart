import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/models/translation_version.dart';
import '../models/dictionary_manifest.dart';
import '../models/downloadable_dictionary.dart';
import '../services/dictionary_paths.dart';

/// Hosted dictionary manifest, next to the translation manifest.
const String dictionaryManifestUrl =
    'https://raw.githubusercontent.com/dhammanana/epitaka_app/refs/heads/main/assets/dictionaries_manifest.json';

final dictionaryManifestProvider = FutureProvider<DictionaryManifest>((
  ref,
) async {
  try {
    final response = await http
        .get(Uri.parse(dictionaryManifestUrl))
        .timeout(const Duration(seconds: 10));
    if (response.statusCode == 200) {
      return DictionaryManifest.fromString(response.body);
    }
  } catch (_) {
    // Offline or bad reply: the local dictionaries still work.
  }
  return const DictionaryManifest();
});

/// Dictionaries currently installed in the app's dictionaries folder.
final localDictionaryVersionsProvider =
    FutureProvider<List<DownloadableDictionaryVersion>>((ref) async {
      try {
        final dir = await getDictionaryDirectory();
        return DictionaryFilenameParser.scanDirectory(dir);
      } catch (_) {
        return const [];
      }
    });

/// Manifest versions merged with what is installed locally.
final mergedDictionaryVersionsProvider =
    FutureProvider<List<DownloadableDictionaryVersion>>((ref) async {
      final local = await ref.watch(localDictionaryVersionsProvider.future);
      final manifest = await ref.watch(dictionaryManifestProvider.future);

      final merged = <DownloadableDictionaryVersion>[];
      final byId = <String, int>{};

      for (final v in local) {
        byId[v.id] = merged.length;
        merged.add(v);
      }
      for (final v in manifest.allVersions) {
        final idx = byId[v.id];
        if (idx == null) {
          byId[v.id] = merged.length;
          merged.add(v);
        } else {
          final localVersion = merged[idx];
          merged[idx] = v.copyWith(
            filename: localVersion.filename,
            isAvailable: true,
          );
        }
      }
      return merged;
    });

/// Language display name from the dictionary manifest, with the translation
/// registry as the fallback.
String dictionaryLanguageEnglishName(DictionaryManifest manifest, String code) {
  final info = manifest.languageNames[code];
  if (info != null) return info.englishName;
  return TranslationLanguageRegistry.englishName(code);
}

String dictionaryLanguageNativeName(DictionaryManifest manifest, String code) {
  final info = manifest.languageNames[code];
  if (info != null) return info.nativeName;
  return TranslationLanguageRegistry.nativeName(code);
}
