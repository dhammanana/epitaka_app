import 'package:flutter_test/flutter_test.dart';

import 'package:epitaka/features/reader/utils/reader_quote_utils.dart';

void main() {
  test('a label without "p." changes with its page', () {
    expect(
      templateWithPageSystem('- {book_id} PTS {pts_page}', 'vri'),
      '- {book_id} VRI {vri_page}',
    );
  });

  test('a title line is known despite page marks inside it', () {
    // Real rows: the sentence holds a mark that the heading title lacks.
    expect(
      isTitleLine('KaccāyanaO0.1 dhātu mañjūsā', 'Kaccāyana  dhātu mañjūsā'),
      isTrue,
    );
    expect(isTitleLine('Catukkanayo paṭhamajjhānaṃ', 'Catukkanayo '), isFalse);
  });

  test('a title line is known despite its numbering', () {
    // Real rows.
    expect(isTitleLine('Pathamapariccheda', '1. Pathamapariccheda'), isTrue);
    expect(
      isTitleLine('Sīlakkhandhavaggapāḷi', '(DN) Sīlakkhandhavaggapāḷi'),
      isTrue,
    );
    expect(isTitleLine('(1)', '2.'), isFalse);
  });

  test('a page field in capitals is not a page field', () {
    // Copy fills in lower-case fields only.
    expect(templatePageSystem('- {book_id} PTS p.{PTS_PAGE}'), isNull);
    expect(templatePageSystem('- {book_id} pts p.{pts_page}'), 'pts');
  });
}
