import 'package:drift/drift.dart' show Variable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/translation_database.dart';
import '../../../core/providers/database_provider.dart';
import '../../../core/providers/settings_provider.dart';

/// A heading's explanation, read from the English translation database.
class SectionDescription {
  /// The short description — what the section is about, in a sentence.
  final String title;

  /// The summary — the fuller explanation of the section.
  final String text;

  const SectionDescription({required this.title, required this.text});
}

/// The language whose database ships the section descriptions and summaries:
/// `epitaka_en.db`. The English package is the only one that carries them, so
/// the summary is read from it even when the reader is reading in another
/// translation — otherwise the ⓘ button vanished for anyone whose first
/// enabled translation was not English.
const String kSectionSummaryLang = 'en';

/// Languages to try for a section description, in order: English first (the
/// DB that ships the summaries), then the reading language so a translation
/// database that carries its own `descriptions` table is still used when the
/// English DB is not installed.
///
/// Unlike the old version this no longer depends on whether the translation
/// is displayed: the summary belongs to the section, not to the layout.
final sectionDescriptionLangsProvider = Provider<List<String>>((ref) {
  final settings = ref.watch(settingsProvider);
  final reading = settings.enabledTranslations.isNotEmpty
      ? settings.enabledTranslations.first
      : settings.primaryTranslationLang;
  return <String>[
    kSectionSummaryLang,
    if (reading.isNotEmpty && reading != kSectionSummaryLang) reading,
  ];
});

/// Languages whose database is known to carry the `descriptions` table.
///
/// The translation databases are built one at a time; only those built with
/// the table can explain a section. Cached, because the probe would otherwise
/// run for every heading on screen on every rebuild.
final _langsWithDescriptions = <String>{};

/// Whether [db] of [lang] has the `descriptions` table.
Future<bool> hasDescriptionsTable(TranslationDatabase db, String lang) async {
  if (_langsWithDescriptions.contains(lang)) return true;
  try {
    final rows = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type='table' "
          "AND name='descriptions'",
        )
        .get();
    if (rows.isEmpty) return false;
    _langsWithDescriptions.add(lang);
    return true;
  } catch (_) {
    return false;
  }
}

/// The description of one heading, or null when no available database has one
/// for it.
///
/// Keyed by book and paragraph, so scrolling past a heading and back does not
/// query the database again.
final sectionDescriptionProvider = FutureProvider.autoDispose
    .family<SectionDescription?, ({String bookId, int paraId})>((
      ref,
      query,
    ) async {
      for (final lang in ref.watch(sectionDescriptionLangsProvider)) {
        final description = await _readDescription(
          ref,
          lang: lang,
          bookId: query.bookId,
          paraId: query.paraId,
        );
        if (description != null) return description;
      }
      return null;
    });

Future<SectionDescription?> _readDescription(
  Ref ref, {
  required String lang,
  required String bookId,
  required int paraId,
}) async {
  final db = await ref.watch(translationDbProvider(lang).future);
  if (db == null) return null;
  if (!await hasDescriptionsTable(db, lang)) return null;
  try {
    var rows = await db
        .customSelect(
          'SELECT description, summary FROM descriptions '
          'WHERE book_id = ? AND para_id = ? AND lang = ? LIMIT 1',
          variables: [
            Variable.withString(bookId),
            Variable.withInt(paraId),
            Variable.withString(lang),
          ],
        )
        .get();
    if (rows.isEmpty) {
      // A build may leave `lang` empty; the book and paragraph already
      // identify the section, so one row of it is still the right one.
      rows = await db
          .customSelect(
            'SELECT description, summary FROM descriptions '
            'WHERE book_id = ? AND para_id = ? LIMIT 1',
            variables: [Variable.withString(bookId), Variable.withInt(paraId)],
          )
          .get();
    }
    if (rows.isEmpty) return null;

    final description =
        (rows.first.data['description'] as String?)?.trim() ?? '';
    final summary = (rows.first.data['summary'] as String?)?.trim() ?? '';
    if (description.isEmpty && summary.isEmpty) return null;

    return SectionDescription(
      title: description.isNotEmpty
          ? description
          : summary.split('\n').first.trim(),
      text: summary.isNotEmpty ? summary : description,
    );
  } catch (_) {
    return null;
  }
}
