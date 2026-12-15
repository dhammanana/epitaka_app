import 'dart:io';

import 'package:path/path.dart' as p;

/// One downloadable dictionary version, described by the manifest and/or found
/// on disk.
///
/// File naming follows the translation convention:
/// `dict_<languageCode>_<versionKey>.db` (e.g. `dict_vi_pali_vietnamese_1.db`).
class DownloadableDictionaryVersion {
  /// Two-letter language code matching a translation language (e.g. `vi`).
  final String languageCode;

  /// Stable key inside the language, e.g. `pali_vietnamese_1`. Used for the
  /// filename, SharedPreferences keys and the dictionary-list id.
  final String versionKey;

  /// Human-readable name shown in settings.
  final String displayName;

  final String? author;
  final String? description;
  final int? entryCount;

  /// The dictionary to pick automatically for this language when more than
  /// one version exists.
  final bool isDefault;

  final String? downloadUrl;

  /// Size of the zip in bytes.
  final int? fileSize;

  /// Size of the extracted .db file in bytes.
  final int? dbSize;

  /// Last updated date (`yyyy-MM-dd`).
  final String? updatedAt;

  /// SHA-256 of the .db inside the zip.
  final String? checksum;

  /// Whether the database file exists locally.
  final bool isAvailable;

  /// Filename in the dictionaries directory.
  final String filename;

  const DownloadableDictionaryVersion({
    required this.languageCode,
    required this.versionKey,
    required this.displayName,
    this.author,
    this.description,
    this.entryCount,
    this.isDefault = false,
    this.downloadUrl,
    this.fileSize,
    this.dbSize,
    this.updatedAt,
    this.checksum,
    this.isAvailable = false,
    required this.filename,
  });

  /// Stable id: `<languageCode>_<versionKey>`.
  String get id => '${languageCode}_$versionKey';

  /// Id used in the shared dictionary list/order store.
  String get listId => 'dl_$id';

  bool get hasDownloadUrl => downloadUrl != null && downloadUrl!.isNotEmpty;

  static String buildFilename(String languageCode, String versionKey) =>
      'dict_${languageCode}_$versionKey.db';

  static String filenameForId(String id) {
    final split = id.indexOf('_');
    if (split <= 0 || split + 1 >= id.length) return '';
    return buildFilename(id.substring(0, split), id.substring(split + 1));
  }

  factory DownloadableDictionaryVersion.fromJson(
    String languageCode,
    String versionKey,
    Map<String, dynamic> json,
  ) {
    return DownloadableDictionaryVersion(
      languageCode: languageCode,
      versionKey: versionKey,
      displayName: json['displayName'] as String? ?? versionKey,
      author: json['author'] as String?,
      description: json['description'] as String?,
      entryCount: json['entryCount'] as int?,
      isDefault: json['default'] as bool? ?? false,
      downloadUrl: json['url'] as String?,
      fileSize: json['size'] as int?,
      dbSize: json['dbSize'] as int?,
      updatedAt: json['updated'] as String?,
      checksum: json['checksum'] as String?,
      filename: buildFilename(languageCode, versionKey),
    );
  }

  Map<String, dynamic> toJson() => {
    'displayName': displayName,
    if (author != null && author!.isNotEmpty) 'author': author,
    if (description != null && description!.isNotEmpty)
      'description': description,
    if (entryCount != null) 'entryCount': entryCount,
    if (isDefault) 'default': true,
    if (downloadUrl != null) 'url': downloadUrl,
    if (fileSize != null) 'size': fileSize,
    if (dbSize != null) 'dbSize': dbSize,
    if (updatedAt != null) 'updated': updatedAt,
    if (checksum != null) 'checksum': checksum,
  };

  DownloadableDictionaryVersion copyWith({
    String? languageCode,
    String? versionKey,
    String? displayName,
    String? author,
    String? description,
    int? entryCount,
    bool? isDefault,
    String? downloadUrl,
    int? fileSize,
    int? dbSize,
    String? updatedAt,
    String? checksum,
    bool? isAvailable,
    String? filename,
  }) {
    return DownloadableDictionaryVersion(
      languageCode: languageCode ?? this.languageCode,
      versionKey: versionKey ?? this.versionKey,
      displayName: displayName ?? this.displayName,
      author: author ?? this.author,
      description: description ?? this.description,
      entryCount: entryCount ?? this.entryCount,
      isDefault: isDefault ?? this.isDefault,
      downloadUrl: downloadUrl ?? this.downloadUrl,
      fileSize: fileSize ?? this.fileSize,
      dbSize: dbSize ?? this.dbSize,
      updatedAt: updatedAt ?? this.updatedAt,
      checksum: checksum ?? this.checksum,
      isAvailable: isAvailable ?? this.isAvailable,
      filename: filename ?? this.filename,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DownloadableDictionaryVersion &&
          other.languageCode == languageCode &&
          other.versionKey == versionKey);

  @override
  int get hashCode => Object.hash(languageCode, versionKey);
}

/// Parses local database filenames into versions.
class DictionaryFilenameParser {
  static final _pattern = RegExp(r'^dict_([a-z]{2})_([a-z0-9_]+)\.db$');

  static bool matches(String filename) => _pattern.hasMatch(filename);

  static (String, String)? parse(String filename) {
    final m = _pattern.firstMatch(filename);
    if (m == null) return null;
    return (m.group(1)!, m.group(2)!);
  }

  static List<DownloadableDictionaryVersion> scanDirectory(Directory dir) {
    final result = <DownloadableDictionaryVersion>[];
    try {
      for (final file in dir.listSync().whereType<File>()) {
        final name = p.basename(file.path);
        final parsed = parse(name);
        if (parsed == null) continue;
        try {
          if (file.lengthSync() == 0) continue;
        } catch (_) {
          continue;
        }
        final (lang, key) = parsed;
        result.add(
          DownloadableDictionaryVersion(
            languageCode: lang,
            versionKey: key,
            displayName: key,
            filename: name,
            isAvailable: true,
          ),
        );
      }
    } catch (_) {}
    return result;
  }
}
