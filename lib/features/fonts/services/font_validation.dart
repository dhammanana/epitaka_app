import 'dart:typed_data';

import '../../../core/utils/app_localizations.dart';

/// A user-facing reason an imported file was rejected.
///
/// [message] is the English text. [localizedMessage] returns the same reason
/// in the app's language, so the import screen can show it translated.
class FontValidationException implements Exception {
  final String message;

  const FontValidationException(this.message);

  /// The reason in the app's current language, or English where no
  /// translation exists.
  String localizedMessage(AppLocalizations loc) => switch (message) {
    tooSmall => loc.fontTooSmall,
    collection => loc.fontCollectionUnsupported,
    woff => loc.fontWebUnsupported('.woff'),
    woff2 => loc.fontWebUnsupported('.woff2'),
    notAFont => loc.fontNotAFont,
    damaged => loc.fontDamaged,
    tooLarge => loc.fontTooLarge,
    libraryFull => loc.fontLibraryFull(16),
    _ => message,
  };

  static const tooSmall = 'This file is too small to be a font.';
  static const collection =
      'Font collections (.ttc) are not supported. Import a single font file.';
  static const woff =
      'Web fonts (.woff) are not supported. Import a .ttf or .otf file.';
  static const woff2 =
      'Web fonts (.woff2) are not supported. Import a .ttf or .otf file.';
  static const notAFont =
      'This file is not a valid OpenType font. Import a .ttf or .otf file.';
  static const damaged =
      'This font file is damaged or incomplete. Try another copy of the font.';
  static const tooLarge =
      'This font is larger than 32 MB. Import a smaller file.';
  static const libraryFull = 'You can import up to 16 fonts. Remove one first.';

  @override
  String toString() => message;
}

/// Largest custom font accepted, in bytes (32 MB).
const int maxCustomFontBytes = 32 * 1024 * 1024;

/// Whether [bytes] is larger than the per-file cap. A file exactly at the cap
/// is accepted.
bool isOverSizeCap(Uint8List bytes) => bytes.length > maxCustomFontBytes;

/// The stored extension for a font file, derived from its leading SFNT magic
/// bytes — never from the name the user picked.
///
/// Accepts a single-face TrueType (`0x00010000` or `true`) or CFF (`OTTO`)
/// font. Collections (`ttcf`) and web fonts (`wOFF`/`wOF2`) are rejected with
/// a specific message, as is anything unreadable.
String fontExtensionFromMagic(Uint8List bytes) {
  if (bytes.length < 4) {
    throw const FontValidationException(FontValidationException.tooSmall);
  }
  final b0 = bytes[0];
  final b1 = bytes[1];
  final b2 = bytes[2];
  final b3 = bytes[3];

  // 0x00010000
  if (b0 == 0x00 && b1 == 0x01 && b2 == 0x00 && b3 == 0x00) return '.ttf';
  // OTTO
  if (b0 == 0x4F && b1 == 0x54 && b2 == 0x54 && b3 == 0x4F) return '.otf';
  // true
  if (b0 == 0x74 && b1 == 0x72 && b2 == 0x75 && b3 == 0x65) return '.ttf';

  // ttcf
  if (b0 == 0x74 && b1 == 0x74 && b2 == 0x63 && b3 == 0x66) {
    throw const FontValidationException(FontValidationException.collection);
  }
  // wOFF
  if (b0 == 0x77 && b1 == 0x4F && b2 == 0x46 && b3 == 0x46) {
    throw const FontValidationException(FontValidationException.woff);
  }
  // wOF2
  if (b0 == 0x77 && b1 == 0x4F && b2 == 0x46 && b3 == 0x32) {
    throw const FontValidationException(FontValidationException.woff2);
  }
  throw const FontValidationException(FontValidationException.notAFont);
}

/// What [inspectFont] read from a font file.
class FontFileInfo {
  /// `.ttf` or `.otf`, from the magic bytes.
  final String extension;

  /// The name stored inside the font, or null when it has none readable.
  final String? name;

  const FontFileInfo({required this.extension, this.name});
}

const _damaged = FontValidationException(FontValidationException.damaged);

/// Checks that [bytes] is a whole single-face font and reads its name.
///
/// Flutter's font loader accepts any bytes without an error and then draws
/// nothing, so a cut-off or corrupt file must be caught here: every table the
/// renderer needs has to be listed and lie inside the file.
FontFileInfo inspectFont(Uint8List bytes) {
  final extension = fontExtensionFromMagic(bytes);
  if (bytes.length < 12) throw _damaged;
  final data = ByteData.sublistView(bytes);
  final numTables = data.getUint16(4);
  if (numTables == 0 || 12 + numTables * 16 > bytes.length) throw _damaged;

  final tables = <String, (int, int)>{};
  for (var i = 0; i < numTables; i++) {
    final record = 12 + i * 16;
    final tag = String.fromCharCodes(bytes, record, record + 4);
    final offset = data.getUint32(record + 8);
    final length = data.getUint32(record + 12);
    if (offset + length > bytes.length) throw _damaged;
    tables[tag] = (offset, length);
  }
  const required = ['cmap', 'head', 'hhea', 'hmtx', 'maxp'];
  if (!required.every(tables.containsKey)) throw _damaged;
  final hasOutlines =
      (tables.containsKey('glyf') && tables.containsKey('loca')) ||
      tables.containsKey('CFF ') ||
      tables.containsKey('CFF2');
  if (!hasOutlines) throw _damaged;

  final nameTable = tables['name'];
  return FontFileInfo(
    extension: extension,
    name: nameTable == null ? null : _readName(bytes, data, nameTable),
  );
}

/// The font's display name: the full name (ID 4) without a trailing
/// "Regular", else the typographic family (ID 16), else the family (ID 1).
/// The full name keeps a bold and a regular import of one family apart.
String? _readName(Uint8List bytes, ByteData data, (int, int) table) {
  final (start, length) = table;
  if (length < 6) return null;
  final count = data.getUint16(start + 2);
  final stringsStart = start + data.getUint16(start + 4);
  if (6 + count * 12 > length) return null;

  String? best(int nameId) {
    String? found;
    var foundRank = 0;
    for (var i = 0; i < count; i++) {
      final record = start + 6 + i * 12;
      if (data.getUint16(record + 6) != nameId) continue;
      final platform = data.getUint16(record);
      final encoding = data.getUint16(record + 2);
      final language = data.getUint16(record + 4);
      final rank = switch (platform) {
        3 when language == 0x409 => 4,
        3 => 3,
        0 => 2,
        1 when encoding == 0 && language == 0 => 1,
        _ => 0,
      };
      if (rank <= foundRank) continue;
      final offset = stringsStart + data.getUint16(record + 10);
      final size = data.getUint16(record + 8);
      if (offset + size > bytes.length) continue;
      final String text;
      if (platform == 1) {
        text = String.fromCharCodes(bytes, offset, offset + size);
      } else {
        text = String.fromCharCodes([
          for (var j = 0; j + 1 < size; j += 2) data.getUint16(offset + j),
        ]);
      }
      final clean = text.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '').trim();
      if (clean.isEmpty) continue;
      found = clean;
      foundRank = rank;
    }
    return found;
  }

  var name = best(4);
  if (name != null && name.endsWith(' Regular')) {
    name = name.substring(0, name.length - ' Regular'.length);
  }
  name ??= best(16) ?? best(1);
  if (name == null) return null;
  return name.length > 80 ? name.substring(0, 80) : name;
}
