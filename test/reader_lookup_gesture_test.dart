import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:epitaka/core/providers/settings_provider.dart'
    show WordLookupGesture;
import 'package:epitaka/core/utils/pali_script_converter.dart' show Script;
import 'package:epitaka/features/reader/providers/reader_dictionary_lookup_controller.dart';
import 'package:epitaka/features/reader/providers/reader_lookup_highlight_provider.dart';
import 'package:epitaka/features/reader/providers/reader_provider.dart'
    show LineData, ParagraphData;
import 'package:epitaka/features/reader/utils/reader_word_hit_test.dart';
import 'package:epitaka/shared/widgets/reading_paragraph.dart';

/// Unit tests for [ReaderDictionaryLookupController] — the tap-gesture +
/// word-lookup logic that previously lived inside `_ReaderScreenState`.
///
/// The controller's word finder is injected as a stub so the pure gesture
/// logic (double-tap window, movement invalidation, single-tap conditions,
/// multi-touch suppression) is tested without any rendering.
void main() {
  final key = GlobalKey();

  ReaderDictionaryLookupController makeController({
    WordLookupGesture gesture = WordLookupGesture.doubleTap,
    String? word = 'dhamma',
  }) {
    return ReaderDictionaryLookupController(
      wordFinder: (_, _) => word,
    )..gesture = gesture;
  }

  const p = Offset(200, 300);
  const p2 = Offset(230, 330); // ~42.4px from p (over the 40px slop)

  /// A clean single-tap (down + up) against [c] in single-tap mode.
  TapLookupResult singleTap(ReaderDictionaryLookupController c,
      {Offset at = p, int upMs = 100, bool hasSelection = false}) {
    c.handlePointerDown(
      pointer: 1,
      localPosition: at,
      globalPosition: at,
      timestampMs: 0,
      contentHitTestKey: key,
    );
    return c.handlePointerUp(
      pointer: 1,
      globalPosition: at,
      timestampMs: upMs,
      contentHitTestKey: key,
      hasSelection: hasSelection,
    );
  }

  group('double-tap mode', () {
    test('two quick taps within window → lookup', () {
      final c = makeController();
      expect(
        c
            .handlePointerDown(
              pointer: 1,
              localPosition: p,
              globalPosition: p,
              timestampMs: 0,
              contentHitTestKey: key,
            )
            .shouldLookup,
        isFalse,
        reason: 'first tap is only the first half of the double-tap',
      );
      final result = c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 200,
        contentHitTestKey: key,
      );
      expect(result.shouldLookup, isTrue);
      expect(result.word, 'dhamma');
    });

    test('second tap too slow (outside 400ms) → no lookup', () {
      final c = makeController();
      c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 0,
        contentHitTestKey: key,
      );
      final result = c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 500,
        contentHitTestKey: key,
      );
      expect(result.shouldLookup, isFalse);
    });

    test('second tap too far (outside 40px slop) → no lookup', () {
      final c = makeController();
      c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 0,
        contentHitTestKey: key,
      );
      final result = c.handlePointerDown(
        pointer: 1,
        localPosition: p2,
        globalPosition: p2,
        timestampMs: 100,
        contentHitTestKey: key,
      );
      expect(result.shouldLookup, isFalse);
    });

    test('movement between taps invalidates the pending double-tap', () {
      final c = makeController();
      c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 0,
        contentHitTestKey: key,
      );
      // Scroll away (30px > 10px slop) then tap again quickly: this used to
      // be misread as the second half of a double-tap, opening the
      // dictionary for a random word.
      c.handlePointerMove(1, p + const Offset(30, 0));
      final result = c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 100,
        contentHitTestKey: key,
      );
      expect(result.shouldLookup, isFalse);
    });

    test('single-tap mode ignores pointer-up entirely', () {
      final c = makeController();
      c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 0,
        contentHitTestKey: key,
      );
      final result = c.handlePointerUp(
        pointer: 1,
        globalPosition: p,
        timestampMs: 100,
        contentHitTestKey: key,
        hasSelection: false,
      );
      expect(result.shouldLookup, isFalse);
    });

    test('movement that is within slop keeps the double-tap pending', () {
      final c = makeController();
      c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 0,
        contentHitTestKey: key,
      );
      // 5px of jitter is not a scroll.
      c.handlePointerMove(1, p + const Offset(5, 0));
      final result = c.handlePointerDown(
        pointer: 1,
        localPosition: p + const Offset(5, 0),
        globalPosition: p + const Offset(5, 0),
        timestampMs: 150,
        contentHitTestKey: key,
      );
      expect(result.shouldLookup, isTrue);
    });

    test('two fingers landing at once are not a double-tap', () {
      final c = makeController();
      c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 0,
        contentHitTestKey: key,
      );
      // Second finger lands 100ms later, 10px away — within the double-tap
      // window, but it must NOT count as the second tap.
      final result = c.handlePointerDown(
        pointer: 2,
        localPosition: p + const Offset(10, 0),
        globalPosition: p + const Offset(10, 0),
        timestampMs: 100,
        contentHitTestKey: key,
      );
      expect(result.shouldLookup, isFalse);
    });
  });

  group('clean tap reporting', () {
    // The widget layer acts on a clean tap even when no lookup fires (the
    // reader deletes a tapped highlight), so pointer-up must report it in
    // both gesture modes.
    test('double-tap mode reports a clean tap without looking up', () {
      final c = makeController();
      c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 0,
        contentHitTestKey: key,
      );
      final result = c.handlePointerUp(
        pointer: 1,
        globalPosition: p,
        timestampMs: 100,
        contentHitTestKey: key,
        hasSelection: false,
      );
      expect(result.shouldLookup, isFalse);
      expect(result.wasTap, isTrue);
    });

    test('a pointer that moved is not a clean tap', () {
      final c = makeController();
      c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 0,
        contentHitTestKey: key,
      );
      c.handlePointerMove(1, p + const Offset(30, 0));
      final result = c.handlePointerUp(
        pointer: 1,
        globalPosition: p + const Offset(30, 0),
        timestampMs: 100,
        contentHitTestKey: key,
        hasSelection: false,
      );
      expect(result.wasTap, isFalse);
    });

    test('single-tap mode reports the tap that triggered the lookup', () {
      final c = makeController(gesture: WordLookupGesture.singleTap);
      final result = singleTap(c);
      expect(result.shouldLookup, isTrue);
      expect(result.wasTap, isTrue);
    });
  });

  group('single-tap mode', () {
    test('clean tap (down → up, no movement) → lookup', () {
      final c = makeController(gesture: WordLookupGesture.singleTap);
      final result = singleTap(c);
      expect(result.shouldLookup, isTrue);
      expect(result.word, 'dhamma');
    });

    test('movement (scroll/drag) → no lookup', () {
      final c = makeController(gesture: WordLookupGesture.singleTap);
      c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 0,
        contentHitTestKey: key,
      );
      c.handlePointerMove(1, p + const Offset(30, 0));
      final result = c.handlePointerUp(
        pointer: 1,
        globalPosition: p + const Offset(30, 0),
        timestampMs: 100,
        contentHitTestKey: key,
        hasSelection: false,
      );
      expect(result.shouldLookup, isFalse);
    });

    test('active text selection (long-press) → no lookup', () {
      final c = makeController(gesture: WordLookupGesture.singleTap);
      final result = singleTap(c, hasSelection: true);
      expect(result.shouldLookup, isFalse);
    });

    test('press held too long (> 500ms) → no lookup', () {
      final c = makeController(gesture: WordLookupGesture.singleTap);
      final result = singleTap(c, upMs: 600);
      expect(result.shouldLookup, isFalse);
    });

    test('pointer-cancel aborts the pending tap', () {
      final c = makeController(gesture: WordLookupGesture.singleTap);
      c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 0,
        contentHitTestKey: key,
      );
      c.handlePointerCancel(1);
      final result = c.handlePointerUp(
        pointer: 1,
        globalPosition: p,
        timestampMs: 100,
        contentHitTestKey: key,
        hasSelection: false,
      );
      expect(result.shouldLookup, isFalse);
    });

    test('two-finger tap → no lookup on the first finger-up', () {
      final c = makeController(gesture: WordLookupGesture.singleTap);
      c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 0,
        contentHitTestKey: key,
      );
      c.handlePointerDown(
        pointer: 2,
        localPosition: p + const Offset(20, 0),
        globalPosition: p + const Offset(20, 0),
        timestampMs: 50,
        contentHitTestKey: key,
      );
      final result = c.handlePointerUp(
        pointer: 1,
        globalPosition: p,
        timestampMs: 100,
        contentHitTestKey: key,
        hasSelection: false,
      );
      expect(result.shouldLookup, isFalse,
          reason: 'a two-finger gesture must never open the dictionary');
    });

    test('a double-tap gesture looks up once (dedup blocks the second)', () {
      final c = makeController(gesture: WordLookupGesture.singleTap);
      // First tap.
      final first = singleTap(c);
      expect(first.shouldLookup, isTrue);
      // Second tap of the double-tap, same word — dedup suppresses it until
      // openDictionary resets the guard (as the widget layer does).
      final second = singleTap(c);
      expect(second.shouldLookup, isFalse);
    });
  });

  group('gesture switching & dedup', () {
    test('setGesture clears stale tap state from the previous mode', () {
      final c = makeController();
      c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 0,
        contentHitTestKey: key,
      );
      // Switch to single-tap mid-gesture — the stale first tap must not
      // count toward anything.
      c.setGesture(WordLookupGesture.singleTap);
      final result = c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 100,
        contentHitTestKey: key,
      );
      expect(result.shouldLookup, isFalse);
    });

    test('word finder returning a short word yields no lookup', () {
      final c = makeController(word: 'x'); // single char → invalid
      final result = singleTap(c);
      expect(result.shouldLookup, isFalse);
    });

    test('hitFinder propagates full ReaderWordHitResult on single tap', () {
      const hit = ReaderWordHitResult(
        word: 'dhammo',
        rawWord: 'ဓမ္မော',
        paraId: 42,
        lineId: 3,
        segment: 'pali',
        range: TextRange(start: 0, end: 6),
      );
      final c = ReaderDictionaryLookupController(
        hitFinder: (_, _) => hit,
      )..gesture = WordLookupGesture.singleTap;

      final singleResult = singleTap(c);
      expect(singleResult.shouldLookup, isTrue);
      expect(singleResult.word, 'dhammo');
      expect(singleResult.hit?.rawWord, 'ဓမ္မော');
      expect(singleResult.hit?.paraId, 42);
      expect(singleResult.hit?.lineId, 3);
    });

    test('hitFinder propagates full ReaderWordHitResult on double tap', () {
      const hit = ReaderWordHitResult(
        word: 'dhammo',
        rawWord: 'ဓမ္မော',
        paraId: 42,
        lineId: 3,
        segment: 'pali',
        range: TextRange(start: 0, end: 6),
      );
      final c = ReaderDictionaryLookupController(
        hitFinder: (_, _) => hit,
      )..gesture = WordLookupGesture.doubleTap;

      final firstTap = c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 0,
        contentHitTestKey: key,
      );
      expect(firstTap.shouldLookup, isFalse);

      final doubleResult = c.handlePointerDown(
        pointer: 1,
        localPosition: p,
        globalPosition: p,
        timestampMs: 150,
        contentHitTestKey: key,
      );
      expect(doubleResult.shouldLookup, isTrue);
      expect(doubleResult.word, 'dhammo');
      expect(doubleResult.hit?.rawWord, 'ဓမ္မော');
      expect(doubleResult.hit?.paraId, 42);
      expect(doubleResult.hit?.lineId, 3);
    });

    test('ReaderLookupHighlight matching logic', () {
      const highlight = ReaderLookupHighlight(
        bookId: 'dn1',
        paraId: 10,
        lineId: 2,
        segment: 'pali',
        word: 'dhammo',
        rawWord: 'ဓမ္မော',
        range: TextRange(start: 5, end: 11),
      );

      // Exact match
      expect(
        highlight.matches(paraId: 10, lineId: 2, segment: 'pali'),
        isTrue,
      );

      // Different para
      expect(
        highlight.matches(paraId: 11, lineId: 2, segment: 'pali'),
        isFalse,
      );

      // Different line
      expect(
        highlight.matches(paraId: 10, lineId: 3, segment: 'pali'),
        isFalse,
      );

      // Different segment
      expect(
        highlight.matches(paraId: 10, lineId: 2, segment: 'translation'),
        isFalse,
      );

      // Null lineId (e.g. joined text) matches when paraId matches
      expect(
        highlight.matches(paraId: 10, lineId: null, segment: 'pali'),
        isTrue,
      );
    });

    testWidgets('ReadingParagraph highlights tapped lookup word in Pali line', (tester) async {
      const highlight = ReaderLookupHighlight(
        bookId: 'dn1',
        paraId: 10,
        lineId: 1,
        segment: 'pali',
        word: 'dhammo',
        rawWord: 'dhammo',
      );

      final paragraph = ParagraphData(
        paraId: 10,
        lines: const [
          LineData(
            lineId: 1,
            paliText: 'yo ca dhammo sanantano',
            normalizedText: 'yo ca dhammo sanantano',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReadingParagraph(
              paragraph: paragraph,
              script: Script.roman,
              pageNumberingSystem: 'VRI',
              lookupHighlight: highlight,
            ),
          ),
        ),
      );

      final richTextFinder = find.byType(RichText);
      expect(richTextFinder, findsWidgets);

      bool foundHighlightSpan = false;
      for (final element in richTextFinder.evaluate()) {
        final richText = element.widget as RichText;
        richText.text.visitChildren((span) {
          if (span is TextSpan &&
              span.text == 'dhammo' &&
              span.style?.decoration == TextDecoration.underline &&
              span.style?.decorationStyle == TextDecorationStyle.dashed) {
            foundHighlightSpan = true;
            return false;
          }
          return true;
        });
      }

      expect(
        foundHighlightSpan,
        isTrue,
        reason: 'Tapped lookup word "dhammo" must have dashed accent underline',
      );
    });
  });
}
