/// Deleting or recoloring a long selection must act on the WHOLE selection,
/// not on the single line fragment that was tapped: one selection is stored
/// one row per drawn line/segment (that keeps painting exact in every display
/// mode), and every row of it shares one `createdAt` batch stamp.
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:epitaka/features/annotations/models/annotation.dart';
import 'package:epitaka/features/annotations/services/annotation_actions.dart';

Annotation _row(
  String id, {
  DateTime? createdAt,
  String bookId = 'Pet',
  int lineId = 1,
  DateTime? deletedAt,
}) {
  final at = createdAt ?? DateTime(2026, 12, 9, 9);
  return Annotation(
    id: id,
    type: AnnotationType.highlight,
    bookId: bookId,
    paraId: 635,
    lineId: lineId,
    segment: 'pali',
    startOffset: 0,
    endOffset: 6,
    exactText: 'tattha',
    color: HighlightColor.yellow,
    createdAt: at,
    updatedAt: at,
    deletedAt: deletedAt,
  );
}

void main() {
  final batch = DateTime(2026, 12, 9, 10, 30, 15, 250, 7);

  test('rows created from one selection form one group', () {
    final rows = [
      _row('a', createdAt: batch, lineId: 1),
      _row('b', createdAt: batch, lineId: 2),
      _row('c', createdAt: batch, lineId: 3),
    ];

    final group = AnnotationActions.groupMembers(rows, rows[1]);

    expect(group.map((a) => a.id), ['a', 'b', 'c']);
  });

  test('a standalone highlight is its own group', () {
    final rows = [
      _row('a', createdAt: batch),
      _row('other', createdAt: DateTime(2026, 12, 9, 10, 31)),
    ];

    final group = AnnotationActions.groupMembers(rows, rows.first);

    expect(group.map((a) => a.id), ['a']);
  });

  test('the same book in another selection is not included', () {
    final rows = [
      _row('a', createdAt: batch),
      _row('b', createdAt: batch),
      _row('later', createdAt: batch.add(const Duration(seconds: 30))),
    ];

    final group = AnnotationActions.groupMembers(rows, rows.first);

    expect(group.map((a) => a.id), ['a', 'b']);
  });

  test('another book is not included', () {
    final rows = [
      _row('a', createdAt: batch),
      _row('elsewhere', createdAt: batch, bookId: 'MN'),
    ];

    final group = AnnotationActions.groupMembers(rows, rows.first);

    expect(group.map((a) => a.id), ['a']);
  });

  test('already deleted rows are left out', () {
    final rows = [
      _row('a', createdAt: batch),
      _row('gone', createdAt: batch, deletedAt: batch),
    ];

    final group = AnnotationActions.groupMembers(rows, rows.first);

    expect(group.map((a) => a.id), ['a']);
  });

  test('the tapped row is always in its own group', () {
    final tapped = _row('fresh', createdAt: batch);

    final group = AnnotationActions.groupMembers(const [], tapped);

    expect(group.map((a) => a.id), ['fresh']);
  });
}
