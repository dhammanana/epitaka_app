/// The first 16 hex chars of a SHA-256, as the importer writes them.
final _idShape = RegExp(r'^[0-9a-f]{16}$');

/// A font the user imported from a local file.
///
/// The [id] is the SHA-256 of the file bytes (first 16 hex chars), so the same
/// file always maps to the same record. It alone names the stored file and the
/// Flutter family (`ufont_<id>`); the user's file name never reaches either.
class CustomFont {
  final String id;

  /// The name stored inside the font, or the file name when it has none.
  final String name;

  /// `.ttf` or `.otf`, derived from the file's magic bytes on import.
  final String extension;

  const CustomFont({
    required this.id,
    required this.name,
    required this.extension,
  });

  /// Flutter family name the engine registers this font under.
  String get familyName => 'ufont_$id';

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'extension': extension,
  };

  /// Parse one stored record. Returns null (the record is dropped) when a
  /// required field is missing, so one malformed entry never aborts the
  /// restore of the others. Records written before the script declaration was
  /// dropped still carry a `scripts` list; it is ignored.
  static CustomFont? tryFromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    final extension = json['extension'];
    // The id and the extension both go into the stored file's path, so only
    // the shapes the importer itself produces are accepted: a tampered record
    // cannot point a read or a delete outside the font folder.
    if (id is! String || !_idShape.hasMatch(id)) return null;
    if (name is! String || name.isEmpty) return null;
    if (extension != '.ttf' && extension != '.otf') return null;
    return CustomFont(id: id, name: name, extension: extension);
  }
}
