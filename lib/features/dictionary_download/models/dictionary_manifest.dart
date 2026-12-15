import 'dart:convert';

import 'downloadable_dictionary.dart';

/// Language display metadata in the dictionary manifest.
class DictionaryLanguageInfo {
  final String code;
  final String englishName;
  final String nativeName;
  const DictionaryLanguageInfo(this.code, this.englishName, this.nativeName);
}

/// The hosted dictionary manifest (`assets/dictionaries_manifest.json`).
class DictionaryManifest {
  final int version;
  final Map<String, List<DownloadableDictionaryVersion>> languages;
  final Map<String, DictionaryLanguageInfo> languageNames;

  const DictionaryManifest({
    this.version = 1,
    this.languages = const {},
    this.languageNames = const {},
  });

  List<DownloadableDictionaryVersion> get allVersions =>
      languages.values.expand((v) => v).toList();

  List<DownloadableDictionaryVersion> versionsFor(String languageCode) =>
      languages[languageCode] ?? const [];

  /// The default dictionary for [languageCode]: the version marked default,
  /// otherwise the first version listed.
  DownloadableDictionaryVersion? defaultFor(String languageCode) {
    final versions = versionsFor(languageCode);
    if (versions.isEmpty) return null;
    for (final v in versions) {
      if (v.isDefault) return v;
    }
    return versions.first;
  }

  factory DictionaryManifest.fromJson(Map<String, dynamic> json) {
    final version = json['version'] as int? ?? 1;
    final langData = json['languages'] as Map<String, dynamic>? ?? {};
    final languages = <String, List<DownloadableDictionaryVersion>>{};
    final names = <String, DictionaryLanguageInfo>{};

    for (final entry in langData.entries) {
      final code = entry.key;
      final data = entry.value as Map<String, dynamic>;
      names[code] = DictionaryLanguageInfo(
        code,
        (data['englishName'] as String?) ?? code,
        (data['nativeName'] as String?) ?? code,
      );
      final versionsData = data['versions'] as Map<String, dynamic>? ?? {};
      final versions = <DownloadableDictionaryVersion>[];
      for (final vEntry in versionsData.entries) {
        final vData = vEntry.value as Map<String, dynamic>;
        versions.add(
          DownloadableDictionaryVersion.fromJson(code, vEntry.key, vData),
        );
      }
      if (versions.isNotEmpty) languages[code] = versions;
    }

    return DictionaryManifest(
      version: version,
      languages: languages,
      languageNames: names,
    );
  }

  factory DictionaryManifest.fromString(String raw) =>
      DictionaryManifest.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}
