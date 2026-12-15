import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/utils/database_initializer.dart';
import '../../dpd/providers/dictionary_list_provider.dart';
import '../../settings/providers/translation_download_provider.dart';
import '../models/downloadable_dictionary.dart';
import '../providers/dictionary_definitions_provider.dart';
import '../providers/dictionary_manifest_provider.dart';
import 'dictionary_paths.dart';
import 'dictionary_verify.dart';

/// Download-state key used in [translationDownloadProvider] for a dictionary.
String dictionaryDownloadKey(DownloadableDictionaryVersion v) => 'dict_${v.id}';

String _installedDatePrefKey(DownloadableDictionaryVersion v) =>
    'dict_version_updated_${v.id}';

/// Date (`yyyy-MM-dd`) the version currently on disk was installed.
Future<String?> getDictionaryInstalledDate(
  DownloadableDictionaryVersion v, {
  Directory? dir,
}) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_installedDatePrefKey(v));
    if (saved != null && saved.isNotEmpty) return saved;
  } catch (_) {}
  try {
    final folder = dir ?? await getDictionaryDirectory();
    final file = File(p.join(folder.path, v.filename));
    if (!await file.exists() || await file.length() == 0) return null;
    final t = (await file.stat()).modified;
    return '${t.year.toString().padLeft(4, '0')}-'
        '${t.month.toString().padLeft(2, '0')}-'
        '${t.day.toString().padLeft(2, '0')}';
  } catch (_) {
    return null;
  }
}

/// Whether the manifest has a newer version than the installed one.
Future<bool> isDictionaryUpdateAvailable(
  DownloadableDictionaryVersion v, {
  Directory? dir,
}) async {
  if (!v.isAvailable || !v.hasDownloadUrl) return false;
  if (v.updatedAt == null || v.updatedAt!.isEmpty) return false;
  final installed = await getDictionaryInstalledDate(v, dir: dir);
  if (installed == null || installed.isEmpty) return false;
  return installed.compareTo(v.updatedAt!) < 0;
}

Future<void> _afterDictionaryInstalled(
  WidgetRef ref,
  DownloadableDictionaryVersion v,
) async {
  try {
    if (v.updatedAt != null && v.updatedAt!.isNotEmpty) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_installedDatePrefKey(v), v.updatedAt!);
    }
  } catch (_) {}
  _invalidateDictionaryProviders(ref);
}

void _invalidateDictionaryProviders(WidgetRef ref) {
  ref.invalidate(localDictionaryVersionsProvider);
  ref.invalidate(mergedDictionaryVersionsProvider);
  ref.invalidate(dictionaryAvailableProvider);
}

/// Downloads [v] into the dictionaries folder. Progress and errors appear in
/// [translationDownloadProvider] under [dictionaryDownloadKey].
Future<bool> installDictionary(
  WidgetRef ref,
  DownloadableDictionaryVersion v, {
  Directory? dir,
}) async {
  final url = v.downloadUrl;
  if (url == null || url.isEmpty) return false;
  final folder = dir ?? await getDictionaryDirectory(create: true);
  final notifier = ref.read(translationDownloadProvider.notifier);
  final installed = await notifier.downloadCoreAsset(
    url: url,
    filename: v.filename,
    displayName: v.displayName,
    ref: ref,
    versionKey: dictionaryDownloadKey(v),
    expectedBytes: v.fileSize ?? 0,
    resume: true,
    partialKey: v.checksum,
    verify: verifyDictionaryDb,
    swap: (replace, invalidate) async {
      ref
          .read(dictionaryDbReaderProvider)
          .close(p.join(folder.path, v.filename));
      await replace();
    },
    dbDir: folder,
  );
  if (installed) await _afterDictionaryInstalled(ref, v);
  return installed;
}

/// Installs a zip the reader picked from disk as [v].
Future<bool> importDictionaryZip(
  WidgetRef ref,
  DownloadableDictionaryVersion v,
  String zipPath, {
  Directory? dir,
}) async {
  final folder = dir ?? await getDictionaryDirectory(create: true);
  final installed = await ref
      .read(translationDownloadProvider.notifier)
      .importCoreZip(
        zip: File(zipPath),
        filename: v.filename,
        displayName: v.displayName,
        ref: ref,
        versionKey: dictionaryDownloadKey(v),
        verify: verifyDictionaryDb,
        swap: (replace, invalidate) async {
          ref
              .read(dictionaryDbReaderProvider)
              .close(p.join(folder.path, v.filename));
          await replace();
        },
        dbDir: folder,
      );
  if (installed) await _afterDictionaryInstalled(ref, v);
  return installed;
}

/// Deletes the installed database of [v].
Future<bool> deleteDictionaryVersion(
  DownloadableDictionaryVersion v, {
  WidgetRef? ref,
}) async {
  final dir = await getDictionaryDirectory();
  final path = p.join(dir.path, v.filename);
  try {
    ref?.read(dictionaryDbReaderProvider).close(path);
    await cleanWalFiles(path);
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
      return true;
    }
  } catch (_) {}
  return false;
}

/// Auto-downloads the default dictionary for [languageCode] when a translation
/// for that language is installed and no dictionary for it exists yet.
Future<void> autoDownloadDictionaryForLanguage(
  WidgetRef ref,
  String languageCode,
) async {
  try {
    final manifest = await ref.read(dictionaryManifestProvider.future);
    final target = manifest.defaultFor(languageCode);
    if (target == null || !target.hasDownloadUrl) return;

    final local = await ref.read(localDictionaryVersionsProvider.future);
    if (local.any((d) => d.languageCode == languageCode)) return;

    final notifier = ref.read(translationDownloadProvider.notifier);
    final key = dictionaryDownloadKey(target);
    final current = notifier.stateFor(key).status;
    if (current == DownloadStatus.downloading ||
        current == DownloadStatus.extracting) {
      return;
    }
    await installDictionary(ref, target);
  } catch (_) {
    // A failed automatic download must never break the translation flow.
  }
}
