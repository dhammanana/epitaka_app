import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart'
    show compute, debugPrint, visibleForTesting;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/utils/pali_text_utils.dart' show setDownloadedPaliFonts;
import '../models/custom_font.dart';
import '../models/downloadable_font.dart';
import 'font_validation.dart';

/// What [FontLibraryService.restore] found on disk.
class FontLibrarySnapshot {
  final List<DownloadableFont> catalog;
  final Set<String> installed;
  final String? selectedId;
  final List<CustomFont> custom;

  const FontLibrarySnapshot({
    required this.catalog,
    required this.installed,
    required this.selectedId,
    this.custom = const <CustomFont>[],
  });

  DownloadableFont? get selected {
    for (final font in catalog) {
      if (font.id == selectedId) return font;
    }
    return null;
  }
}

/// Downloads Google Fonts into the app, registers them with the engine and
/// remembers which one is used for Pāli reading.
///
/// Fonts live in `<app support>/fonts/<id>.ttf`. Registration uses
/// `FontLoader`, which works at runtime and needs no asset rebuild; a font
/// registered in a session stays available until the process ends, so
/// [restore] re-registers the installed set on every launch.
class FontLibraryService {
  FontLibraryService._();

  static final FontLibraryService instance = FontLibraryService._();

  /// Bundled catalog of downloadable fonts.
  static const String catalogAsset = 'assets/font_catalog.json';

  static const String _installedKey = 'font_library_installed';
  static const String _selectedKey = 'font_library_pali_font';
  static const String _customKey = 'font_library_custom';

  /// Most custom fonts a device may hold.
  static const int maxCustomFonts = 16;

  /// Prefix for runtime font families, so a downloaded font can never
  /// collide with a family declared in `pubspec.yaml`.
  static const String _familyPrefix = 'gfont_';

  /// Flutter family name for a catalog font id.
  static String familyFor(String id) => '$_familyPrefix$id';

  final Set<String> _registered = <String>{};
  List<DownloadableFont>? _catalog;

  /// The last [restore], in flight or finished. A second caller awaits it
  /// instead of repeating the file reads. Discarded by an import or a
  /// removal, whose change a restore already running may have read past.
  Future<FontLibrarySnapshot>? _restoreFuture;

  /// Tail of the queue that runs the custom-font list changes one at a time.
  Future<void> _customQueue = Future<void>.value();

  /// Runs [body] after every earlier custom-list change has finished. Import,
  /// remove and restore each read the stored list, await file work, then save
  /// it; two of them interleaved would save a list missing the other's change.
  Future<T> _serial<T>(Future<T> Function() body) {
    final result = _customQueue.then((_) => body());
    _customQueue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// Forgets a restore or queued change left unfinished by an earlier widget
  /// test. File work started on a test's fake clock never completes, and this
  /// service is a singleton, so the next test would wait on it forever.
  @visibleForTesting
  void resetForTest() {
    _restoreFuture = null;
    _customQueue = Future<void>.value();
  }

  /// The catalog, read from the bundled asset once per process.
  Future<List<DownloadableFont>> catalog() async {
    final cached = _catalog;
    if (cached != null) return cached;
    final raw = await rootBundle.loadString(catalogAsset);
    final list = DownloadableFont.listFromJson(
      jsonDecode(raw) as Map<String, dynamic>,
    );
    _catalog = list;
    return list;
  }

  Future<Directory> _fontDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'fonts'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> _fileFor(String id) async =>
      File(p.join((await _fontDir()).path, '$id.ttf'));

  /// Ids whose file the app believes it has downloaded.
  Future<Set<String>> installedIds() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_installedKey) ?? const <String>[]).toSet();
  }

  /// Id of the font chosen for Pāli reading, or null for the built-in fonts.
  Future<String?> selectedId() async {
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_selectedKey);
    return (id == null || id.isEmpty) ? null : id;
  }

  /// Registers every downloaded and imported font with the engine and applies
  /// the saved choice. The app calls it before the first frame, so the
  /// reader's first build uses the chosen font, and again after an import or
  /// a removal.
  ///
  /// Files that disappeared (cleared storage, failed copy) are dropped from
  /// the installed/custom lists instead of breaking startup.
  ///
  /// The result is kept after it finishes, so a later caller (the picker
  /// opening) gets it without touching the disk. An import or a removal
  /// discards it, so the next call reads the files again; a failed restore
  /// is discarded too, so it can be retried.
  Future<FontLibrarySnapshot> restore() {
    final existing = _restoreFuture;
    if (existing != null) return existing;
    final future = _restore();
    _restoreFuture = future;
    future.then<void>(
      (_) {},
      onError: (Object _) {
        if (identical(_restoreFuture, future)) _restoreFuture = null;
      },
    );
    return future;
  }

  Future<FontLibrarySnapshot> _restore() async {
    final catalog = await this.catalog();
    final installed = await installedIds();
    final kept = <String>{};
    for (final font in catalog) {
      if (!installed.contains(font.id)) continue;
      try {
        final file = await _fileFor(font.id);
        if (!await file.exists()) continue;
        await _registerFile(familyFor(font.id), file);
        kept.add(font.id);
      } catch (e) {
        debugPrint('[FONTS] could not restore ${font.id}: $e');
      }
    }
    if (kept.length != installed.length) await _saveInstalled(kept);

    final selected = await selectedId();
    DownloadableFont? selectedFont;
    for (final font in catalog) {
      if (font.id == selected) selectedFont = font;
    }
    // A choice whose font is gone falls back to the built-in fonts.
    if (selectedFont != null && !kept.contains(selectedFont.id)) {
      selectedFont = null;
      await _saveSelected(null);
    }
    applySelection(selectedFont);

    // Custom records are never pruned for being absent from the catalog; only
    // a file that is definitely gone drops one.
    final custom = await _serial(() async {
      await _sweepPartialCustomFonts();
      return _restoreCustomFonts();
    });

    return FontLibrarySnapshot(
      catalog: catalog,
      installed: kept,
      selectedId: selectedFont?.id,
      custom: custom,
    );
  }

  /// Deletes what an interrupted import left behind: `.part` files, and a
  /// font file that has no stored record (the record save failed after the
  /// file was written). A file that cannot be deleted (still locked) is
  /// logged and skipped — startup must not fail on it. Does nothing when the
  /// folder cannot be read.
  Future<void> _sweepPartialCustomFonts() async {
    final dir = await _fontDirIfReadable();
    if (dir == null) return;
    final records = await customFonts();
    final known = {
      for (final font in records) 'ufont_${font.id}${font.extension}',
    };
    try {
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        final partial = name.endsWith('.part');
        final stem = partial ? name.substring(0, name.length - 5) : name;
        if (!stem.startsWith('ufont_')) continue;
        if (!partial && known.contains(stem)) continue;
        try {
          await entity.delete();
        } catch (e) {
          debugPrint('[FONTS] could not remove leftover $name: $e');
        }
      }
    } catch (e) {
      debugPrint('[FONTS] could not sweep partial fonts: $e');
    }
  }

  /// The font folder when it exists and can be listed, else null. It is not
  /// created, so the caller can tell "no folder yet" from "folder there".
  Future<Directory?> _fontDirIfReadable() async {
    try {
      final base = await getApplicationSupportDirectory();
      final dir = Directory(p.join(base.path, 'fonts'));
      if (!await dir.exists()) return null;
      // Read the whole listing: a folder that cannot be listed throws, and an
      // empty one must still count as read.
      await dir.list().drain<void>();
      return dir;
    } catch (_) {
      return null;
    }
  }

  /// Re-registers the imported fonts. Only a record whose file is definitely
  /// missing is dropped. `File.exists()` is also false for a file the app
  /// cannot check (an unreadable folder, an I/O error), so a record is
  /// dropped only when the folder lists fine and the file is still absent;
  /// otherwise the record and the file stay, and one bad launch never loses
  /// the user's fonts.
  Future<List<CustomFont>> _restoreCustomFonts() async {
    final records = await customFonts();
    final dirReadable = await _fontDirIfReadable() != null;
    final kept = <CustomFont>[];
    for (final font in records) {
      final File file;
      try {
        file = await _customFile(font.id, font.extension);
        if (!await file.exists() && dirReadable) continue;
      } catch (e) {
        debugPrint('[FONTS] could not check custom ${font.id}: $e');
        kept.add(font);
        continue;
      }
      kept.add(font);
      try {
        await _registerFile(font.familyName, file);
      } catch (e) {
        debugPrint('[FONTS] could not restore custom ${font.id}: $e');
      }
    }
    if (kept.length != records.length) await _saveCustomFonts(kept);
    return kept;
  }

  /// Downloads [font], stores it and registers it. [onProgress] receives
  /// 0…1 while the body streams in (not called when the server omits a
  /// length).
  Future<void> download(
    DownloadableFont font, {
    void Function(double progress)? onProgress,
  }) async {
    final uri = Uri.parse(font.url);
    final client = http.Client();
    try {
      final response = await client.send(http.Request('GET', uri));
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}', uri: uri);
      }
      final total = response.contentLength ?? 0;
      final builder = BytesBuilder(copy: false);
      var received = 0;
      await for (final chunk in response.stream) {
        builder.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress?.call(received / total);
      }
      final bytes = builder.takeBytes();
      if (bytes.isEmpty) throw HttpException('Empty response', uri: uri);

      // Write to a .part file first so an interrupted download never leaves
      // a truncated font that the engine would try to load.
      final file = await _fileFor(font.id);
      final partial = File('${file.path}.part');
      await partial.writeAsBytes(bytes, flush: true);
      await partial.rename(file.path);

      await _registerFamily(familyFor(font.id), bytes);
      final installed = await installedIds();
      installed.add(font.id);
      await _saveInstalled(installed);
      _restoreFuture = null;
      onProgress?.call(1);
    } finally {
      client.close();
    }
  }

  /// Deletes a downloaded font. The engine keeps an already-registered
  /// family until the app restarts, but nothing points at it any more.
  Future<void> remove(DownloadableFont font) async {
    try {
      final file = await _fileFor(font.id);
      if (await file.exists()) await file.delete();
      final partial = File('${file.path}.part');
      if (await partial.exists()) await partial.delete();
    } catch (e) {
      debugPrint('[FONTS] could not delete ${font.id}: $e');
    }
    _registered.remove(familyFor(font.id));
    final installed = await installedIds();
    installed.remove(font.id);
    await _saveInstalled(installed);
    _restoreFuture = null;
    if (await selectedId() == font.id) {
      await _saveSelected(null);
      applySelection(null);
    }
  }

  /// Chooses [font] for Pāli reading (null restores the built-in fonts).
  Future<void> select(DownloadableFont? font) async {
    await _saveSelected(font?.id);
    _restoreFuture = null;
    applySelection(font);
  }

  /// The custom fonts currently stored, in the order they were imported.
  Future<List<CustomFont>> customFonts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_customKey) ?? const <String>[];
    final fonts = <CustomFont>[];
    for (final entry in raw) {
      try {
        final decoded = jsonDecode(entry);
        if (decoded is! Map<String, dynamic>) continue;
        final font = CustomFont.tryFromJson(decoded);
        if (font != null) fonts.add(font);
      } catch (_) {
        // A malformed record is dropped; the others still load.
      }
    }
    return fonts;
  }

  /// Validates, stores and registers a font the user picked from a file, then
  /// records it under the name stored inside the font ([fallbackName] when it
  /// has none). The same bytes imported again keep their one record; the
  /// family is already registered, so its selection is unchanged.
  ///
  /// Throws [FontValidationException] with a user-facing message for a bad or
  /// damaged file, a file over 32 MB, or a full library.
  Future<CustomFont> importCustom({
    required Uint8List bytes,
    String? fallbackName,
  }) async {
    if (isOverSizeCap(bytes)) {
      throw const FontValidationException(FontValidationException.tooLarge);
    }
    final info = inspectFont(bytes);
    final id = await _contentId(bytes);
    final name = info.name ?? fallbackName ?? 'Imported font';

    return _serial(() async {
      final existing = await customFonts();
      final replaces = existing.any((font) => font.id == id);
      if (!replaces && existing.length >= maxCustomFonts) {
        throw const FontValidationException(
          FontValidationException.libraryFull,
        );
      }

      final record = CustomFont(id: id, name: name, extension: info.extension);
      final file = await _customFile(id, info.extension);
      final partial = File('${file.path}.part');
      var wroteFile = false;
      try {
        if (!await file.exists()) {
          await partial.writeAsBytes(bytes, flush: true);
          await partial.rename(file.path);
          wroteFile = true;
        }
        await _registerFamily(record.familyName, bytes);
        _restoreFuture = null;
        await _saveCustomFonts([
          for (final font in existing)
            if (font.id != id) font,
          record,
        ]);
      } catch (_) {
        // Never leave a file behind for a font that failed, but keep the
        // file of an earlier import of the same bytes: its record still
        // points at it.
        try {
          if (wroteFile && await file.exists()) await file.delete();
        } catch (_) {}
        try {
          if (await partial.exists()) await partial.delete();
        } catch (_) {}
        rethrow;
      }
      return record;
    });
  }

  /// Registers [bytes] under the family the font will have once imported, so
  /// the import sheet can draw a live preview before anything is stored. A
  /// cancelled import leaves only the registration, which ends with the
  /// process.
  Future<String> previewFamily(Uint8List bytes) async {
    final family = 'ufont_${await _contentId(bytes)}';
    await _registerFamily(family, bytes);
    return family;
  }

  /// Deletes a custom font's file and record. An already-registered family
  /// stays available until the process restarts, but nothing selects it.
  Future<void> removeCustom(String id) => _serial(() async {
    _restoreFuture = null;
    final fonts = await customFonts();
    CustomFont? record;
    for (final font in fonts) {
      if (font.id == id) record = font;
    }
    try {
      final extensions = record == null
          ? const ['.ttf', '.otf']
          : [record.extension];
      for (final extension in extensions) {
        final file = await _customFile(id, extension);
        if (await file.exists()) await file.delete();
        final partial = File('${file.path}.part');
        if (await partial.exists()) await partial.delete();
      }
    } catch (e) {
      debugPrint('[FONTS] could not delete custom font $id: $e');
    }
    _registered.remove('ufont_$id');
    if (record != null) {
      await _saveCustomFonts([
        for (final font in fonts)
          if (font.id != id) font,
      ]);
    }
  });

  /// Points Pāli rendering at [font] for every script it covers, or back at
  /// the built-in fonts when null.
  static void applySelection(DownloadableFont? font) {
    if (font == null) {
      setDownloadedPaliFonts(const {});
      return;
    }
    setDownloadedPaliFonts({
      for (final script in font.scripts) script: familyFor(font.id),
    });
  }

  /// Content-addressed id: the first 16 hex chars of the file's SHA-256. The
  /// same bytes always yield the same file and family name.
  /// Hashing a 32 MB file takes long enough to drop frames, so it runs on a
  /// background isolate.
  static Future<String> _contentId(Uint8List bytes) =>
      compute(_sha256Prefix, bytes);

  Future<File> _customFile(String id, String extension) async =>
      File(p.join((await _fontDir()).path, 'ufont_$id$extension'));

  Future<void> _saveCustomFonts(List<CustomFont> fonts) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_customKey, [
      for (final font in fonts) jsonEncode(font.toJson()),
    ]);
  }

  /// Loads [bytes] under [family]. The family is marked registered only after
  /// the engine accepts it, so a failed load can be retried in this session.
  Future<void> _registerFamily(String family, Uint8List bytes) async {
    if (_registered.contains(family)) return;
    final loader = FontLoader(family);
    loader.addFont(
      Future.value(
        ByteData.view(bytes.buffer, bytes.offsetInBytes, bytes.lengthInBytes),
      ),
    );
    await loader.load();
    _registered.add(family);
  }

  /// Registers [file] under [family], reading it only when the family is not
  /// loaded yet, so a repeat restore costs no file reads.
  Future<void> _registerFile(String family, File file) async {
    if (_registered.contains(family)) return;
    await _registerFamily(family, await file.readAsBytes());
  }

  Future<void> _saveInstalled(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_installedKey, ids.toList()..sort());
  }

  Future<void> _saveSelected(String? id) async {
    final prefs = await SharedPreferences.getInstance();
    if (id == null || id.isEmpty) {
      await prefs.remove(_selectedKey);
    } else {
      await prefs.setString(_selectedKey, id);
    }
  }
}

String _sha256Prefix(Uint8List bytes) =>
    sha256.convert(bytes).toString().substring(0, 16);
