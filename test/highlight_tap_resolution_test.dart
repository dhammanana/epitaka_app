/// Tapping painted text must identify the annotation under the tap, so the
/// reader can offer to delete it without opening the annotations screen.
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:epitaka/core/utils/pali_script_converter.dart' show Script;
import 'package:epitaka/features/annotations/models/annotation.dart';
import 'package:epitaka/features/annotations/services/highlight_interval_resolver.dart';

Annotation _annotation({
  required String id,
  required int start,
  required int end,
  required String exactText,
  String segment = 'pali',
  String? langCode,
}) {
  return Annotation(
    id: id,
    type: AnnotationType.highlight,
    bookId: 'Pet',
    paraId: 634,
    lineId: 1,
    segment: segment,
    langCode: langCode,
    startOffset: start,
    endOffset: end,
    exactText: exactText,
    color: HighlightColor.yellow,
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );
}

void main() {
  const text = '40. Tattha katamo suttavicayo?';
  final sentence = _annotation(
    id: 'sentence',
    start: 0,
    end: text.length,
    exactText: text,
  );
  final wordStart = text.indexOf('suttavicayo');
  final word = _annotation(
    id: 'word',
    start: wordStart,
    end: wordStart + 'suttavicayo'.length,
    exactText: 'suttavicayo',
  );

  test('the tapped offset resolves to the annotation painted there', () {
    final hit = HighlightIntervalResolver.annotationAt(
      strippedText: text,
      offset: wordStart + 2,
      annotations: [sentence, word],
      segmentType: 'pali',
      script: Script.roman,
    );
    expect(hit?.id, 'word');
  });

  test('the shortest covering highlight wins when highlights overlap', () {
    // Later highlights paint on top, so the tap lands on the smallest one.
    final hit = HighlightIntervalResolver.annotationAt(
      strippedText: text,
      offset: wordStart + 2,
      annotations: [word, sentence],
      segmentType: 'pali',
      script: Script.roman,
    );
    expect(hit?.id, 'word');
  });

  test('an offset outside every highlight resolves to nothing', () {
    final hit = HighlightIntervalResolver.annotationAt(
      strippedText: text,
      offset: 1,
      annotations: [word],
      segmentType: 'pali',
      script: Script.roman,
    );
    expect(hit, isNull);
  });

  test('a translation highlight is ignored for a Pāli line', () {
    final english = _annotation(
      id: 'en',
      start: wordStart,
      end: wordStart + 'suttavicayo'.length,
      exactText: 'suttavicayo',
      segment: 'translation',
      langCode: 'en',
    );
    final paliHit = HighlightIntervalResolver.annotationAt(
      strippedText: text,
      offset: wordStart + 2,
      annotations: [english],
      segmentType: 'pali',
      script: Script.roman,
    );
    expect(paliHit, isNull);

    final enHit = HighlightIntervalResolver.annotationAt(
      strippedText: text,
      offset: wordStart + 2,
      annotations: [english],
      segmentType: 'translation',
      langCode: 'en',
      script: Script.roman,
    );
    expect(enHit?.id, 'en');
  });
}
