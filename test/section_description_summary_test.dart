/// Regression test for section summaries.
///
/// The summaries live only in `epitaka_en.db`. The lookup used to follow the
/// reader's first enabled translation, so a Myanmar/Thai reader never saw the
/// ⓘ summary even though the English DB was installed. English must be read
/// first, regardless of the reading language.
library;

import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:epitaka/core/database/translation_database.dart';
import 'package:epitaka/core/providers/database_provider.dart';
import 'package:epitaka/core/providers/settings_provider.dart';
import 'package:epitaka/features/reader/providers/section_description_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'reads the section summary from epitaka_en.db when reading Myanmar',
    () async {
      final en = TranslationDatabase(NativeDatabase.memory());
      await en.customStatement(
        'CREATE TABLE descriptions (book_id TEXT, para_id INT, lang TEXT, '
        'description TEXT, summary TEXT)',
      );
      await en.customInsert(
        'INSERT INTO descriptions (book_id, para_id, lang, description, summary) '
        'VALUES (?, ?, ?, ?, ?)',
        variables: [
          Variable.withString('D-i'),
          Variable.withInt(5),
          Variable.withString('en'),
          Variable.withString('The opening of DN 1.'),
          Variable.withString('A long English summary.'),
        ],
      );
      addTearDown(en.close);

      final settings = SettingsNotifier(null)
        ..state = const AppSettings(enabledTranslations: ['my']);

      final container = ProviderContainer(
        overrides: [
          settingsProvider.overrideWith((ref) => settings),
          translationDbProvider.overrideWith(
            (ref, lang) async => lang == 'en' ? en : null,
          ),
        ],
      );
      addTearDown(container.dispose);

      final description = await container.read(
        sectionDescriptionProvider((bookId: 'D-i', paraId: 5)).future,
      );

      expect(description, isNotNull);
      expect(description!.title, 'The opening of DN 1.');
      expect(description.text, 'A long English summary.');
    },
  );
}
