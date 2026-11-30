/// Unit tests for the shared Outline row model: the flattened row list
/// (tree, collapsed group, collapsed sutta, searching) and the current
/// section rule.
library;

import 'package:flutter_test/flutter_test.dart';

import 'package:epitaka/features/outline/models/outline_models.dart';
import 'package:epitaka/features/outline/models/outline_rows.dart';

OutlineItem _item(int paraId) => OutlineItem(
  paraId: paraId,
  sectionEnd: paraId + 1,
  title: 'Item $paraId',
  level: 10,
);

OutlineSutta _sutta(String title, List<int> paraIds) => OutlineSutta(
  title: title,
  items: [for (final p in paraIds) _item(p)],
);

/// Six suttas, five titled, twelve items (every item `sectionEnd =
/// paraId + 1`, `level: 10`).
List<OutlineGroup> _groups() => [
  OutlineGroup(title: 'G1', suttas: [_sutta('S1', [10, 12]), _sutta('S2', [20, 22])]),
  OutlineGroup(title: 'G2', suttas: [_sutta('S3', [30, 32]), _sutta('', [40, 42])]),
  OutlineGroup(title: 'G3', suttas: [_sutta('S5', [50, 52]), _sutta('S6', [60, 62])]),
];

/// Short row description: `G1`, `S1`, `#10`.
String _label(OutlineRow row) => switch (row) {
  OutlineGroupRow(:final group) => group.title,
  OutlineSuttaRow(:final sutta) => sutta.title,
  OutlineItemRow(:final item) => '#${item.paraId}',
};

bool _never(OutlineItem _) => false;

void main() {
  group('buildOutlineRows', () {
    final groups = _groups();

    test('tree: every group header, every titled sutta label, every item', () {
      final rows = buildOutlineRows(
        groups,
        collapsedGroups: {},
        collapsedSuttas: {},
        matches: _never,
        searching: false,
      );
      expect(
        rows.map(_label).toList(),
        [
          'G1', 'S1', '#10', '#12', 'S2', '#20', '#22', //
          'G2', 'S3', '#30', '#32', '#40', '#42',
          'G3', 'S5', '#50', '#52', 'S6', '#60', '#62',
        ],
      );
      expect(rows, hasLength(20));
    });

    test('collapsed group: its header stays, its suttas and items go', () {
      final rows = buildOutlineRows(
        groups,
        collapsedGroups: {1},
        collapsedSuttas: {},
        matches: _never,
        searching: false,
      );
      expect(rows, hasLength(15));
      expect(rows.map(_label), isNot(contains('S3')));
      expect(rows.map(_label), isNot(contains('#30')));
      expect(rows.map(_label), isNot(contains('#42')));
      expect(rows.map(_label), contains('G2'));
    });

    test('collapsed sutta: its label and items go (key gi * 1000 + si)', () {
      final rows = buildOutlineRows(
        groups,
        collapsedGroups: {},
        collapsedSuttas: {2000},
        matches: _never,
        searching: false,
      );
      expect(rows, hasLength(17));
      expect(rows.map(_label), isNot(contains('S5')));
      expect(rows.map(_label), isNot(contains('#50')));
      expect(rows.map(_label), isNot(contains('#52')));
      expect(rows.map(_label), contains('S6'));
    });

    test('searching: matching items only, no headers, in list order', () {
      final rows = buildOutlineRows(
        groups,
        collapsedGroups: {0, 1},
        collapsedSuttas: {2001},
        matches: (item) => item.title.contains('2'),
        searching: true,
      );
      expect(
        rows.map(_label).toList(),
        ['#12', '#20', '#22', '#32', '#42', '#52', '#62'],
      );
      expect(rows.every((r) => r is OutlineItemRow), isTrue);
    });

    test('a titled sutta with no items gives no label', () {
      final groups = [
        OutlineGroup(title: 'G', suttas: [_sutta('S', [])]),
      ];
      final rows = buildOutlineRows(
        groups,
        collapsedGroups: {},
        collapsedSuttas: {},
        matches: _never,
        searching: false,
      );
      expect(rows.map(_label).toList(), ['G']);
    });
  });

  group('currentOutlineItem', () {
    final groups = _groups();
    int? paraIdOf(int? p) => currentOutlineItem(groups, p)?.paraId;

    test('greatest paraId at or below the reader', () {
      expect(paraIdOf(21), 20);
      expect(paraIdOf(22), 22);
      expect(paraIdOf(45), 42);
      expect(paraIdOf(99), 62);
    });

    test('above the first item, or no position: null', () {
      expect(paraIdOf(9), isNull);
      expect(paraIdOf(null), isNull);
    });

    test('order does not matter: takes the greatest, not the last', () {
      // Group 3's items come before group 1's by paraId in this fixture.
      final shuffled = [
        groups[2],
        groups[0],
        groups[1],
      ];
      expect(currentOutlineItem(shuffled, 99)?.paraId, 62);
      expect(currentOutlineItem(shuffled, 25)?.paraId, 22);
    });
  });
}
