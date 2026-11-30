/// Unit tests for [getReadingParaId]: the paragraph being read is the one
/// that covers the top band of the viewport, not the topmost visible one.
///
/// After a jump (alignment 0.05) the paragraph above the target peeks in at
/// the very top of the list. The topmost-visible rule stored that paragraph
/// as the tab's `currentParaId`, so Contents and Outline marked the row
/// before the one tapped. These cases pin the band rule.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import 'package:epitaka/features/reader/providers/reader_provider.dart';
import 'package:epitaka/features/reader/utils/reader_position_utils.dart';

const _bookId = 'dn1';

/// Paragraphs with `paraId` 1…[count]; the item at index `i` is `paraId`
/// `i + 1`.
ReaderDataState _state(int count) => ReaderDataState(
      bookId: _bookId,
      paragraphs: [
        for (var i = 1; i <= count; i++) ParagraphData(paraId: i),
      ],
      isLoaded: true,
    );

/// One position; [leading] and [trailing] are fractions of the viewport.
ItemPosition _pos(int paraId, double leading, double trailing) =>
    ItemPosition(
      index: paraId - 1,
      itemLeadingEdge: leading,
      itemTrailingEdge: trailing,
    );

/// A paragraph above the viewport entirely (nothing of it on screen).
ItemPosition _scrolledPast(int paraId) =>
    ItemPosition(index: paraId - 1, itemLeadingEdge: -0.4, itemTrailingEdge: 0);

void main() {
  final readerState = _state(400);

  group('getReadingParaId', () {
    test(
        'heading parked just under the top edge after a jump is the one '
        'being read, not the previous paragraph peeking in above it', () {
      final positions = [
        _scrolledPast(348),
        _pos(349, -0.02, 0.02),
        _pos(350, 0.05, 0.15),
        _pos(351, 0.15, 0.3),
      ];
      expect(getReadingParaId(positions, readerState), 350);
    });

    test('a long paragraph whose top has scrolled past counts while it '
        'fills the top', () {
      final positions = [
        _pos(350, -0.5, 0.3),
        _pos(351, 0.3, 0.42),
      ];
      expect(getReadingParaId(positions, readerState), 350);
    });

    test('a heading whose top is inside the band counts', () {
      final positions = [
        _pos(349, -0.02, 0.08),
        _pos(350, 0.08, 0.2),
      ];
      expect(getReadingParaId(positions, readerState), 350);
    });

    test('a top edge on the band boundary counts, with the list\'s '
        'whole-pixel rounding (a first-line jump parks it at 0.1)', () {
      // 805 px viewport: 0.1 * 805 = 80.5 px, reported as 81 px = 0.1006.
      for (final leading in [0.1, 0.1006, 0.102]) {
        final positions = [
          _pos(350, -0.4, 0.1),
          _pos(351, leading, 0.6),
        ];
        expect(getReadingParaId(positions, readerState), 351);
      }
    });

    test('a heading whose top is below the band does not count yet', () {
      final positions = [
        _pos(349, -0.3, 0.2),
        _pos(350, 0.2, 0.35),
      ];
      expect(getReadingParaId(positions, readerState), 349);
    });

    test('nothing visible gives null', () {
      expect(getReadingParaId([], readerState), isNull);
      expect(getReadingParaId(null, readerState), isNull);
      expect(getReadingParaId([_scrolledPast(350)], readerState), isNull);
    });

    test('one paragraph below the band is taken (topmost visible)', () {
      expect(getReadingParaId([_pos(350, 0.3, 0.45)], readerState), 350);
    });

    test('the order of the positions does not matter', () {
      final positions = [
        _pos(351, 0.15, 0.3),
        _pos(350, 0.05, 0.15),
        _scrolledPast(348),
        _pos(349, -0.02, 0.02),
      ];
      expect(getReadingParaId(positions, readerState), 350);
    });

    test('the band is a parameter', () {
      final positions = [
        _pos(349, -0.02, 0.08),
        _pos(350, 0.08, 0.2),
      ];
      expect(getReadingParaId(positions, readerState, band: 0.05), 349);
      expect(getReadingParaId(positions, readerState, band: 0.05), 349);
      expect(getReadingParaId(positions, readerState, band: 0.06), 349);
      // The boundary itself counts (a first-line jump parks the top at 0.1).
      expect(getReadingParaId(positions, readerState, band: 0.08), 350);
      expect(getReadingParaId(positions, readerState, band: 0.2), 350);
      expect(kReadingBand, 0.1);
    });

    test('an index outside the paragraphs gives null', () {
      final positions = [_pos(500, 0.05, 0.15)];
      expect(getReadingParaId(positions, readerState), isNull);
      expect(getReadingParaId([_pos(1, 0.05, 0.15)], _state(0)), isNull);
    });

    test('getCurrentParaId keeps its threshold rule (top edge at or past '
        'the threshold, else the topmost visible)', () {
      // Case (a): at 0.0 the peeking paragraph is skipped for the heading;
      // case (d): at 0.0 the heading below the top edge is already taken.
      expect(
        getCurrentParaId(
          [_pos(349, -0.02, 0.02), _pos(350, 0.05, 0.15)],
          readerState,
          threshold: 0.0,
        ),
        350,
      );
      expect(
        getCurrentParaId(
          [_pos(349, -0.3, 0.2), _pos(350, 0.2, 0.35)],
          readerState,
          threshold: 0.0,
        ),
        350,
        reason: 'the 0.0 rule takes a heading whose top is at 0.2, '
            'which is what the desktop panel got wrong',
      );
    });
  });
}
