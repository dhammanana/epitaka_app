import 'outline_models.dart';

/// One row of the flattened Outline list, shared by the phone screen and
/// the desktop panel (both build their rows with [buildOutlineRows]).
sealed class OutlineRow {
  const OutlineRow();
}

/// A vagga (level-2) header. [index] is the group's index in `groups`.
final class OutlineGroupRow extends OutlineRow {
  final int index;
  final OutlineGroup group;

  const OutlineGroupRow({required this.index, required this.group});
}

/// A sutta (level-4) label. [groupIndex] and [suttaIndex] give the sutta's
/// position in `groups`; `buildOutlineRows` reads a collapsed sutta by the
/// key `groupIndex * 1000 + suttaIndex`. Neither widget collapses suttas
/// today.
final class OutlineSuttaRow extends OutlineRow {
  final int groupIndex;
  final int suttaIndex;
  final OutlineSutta sutta;

  const OutlineSuttaRow({
    required this.groupIndex,
    required this.suttaIndex,
    required this.sutta,
  });
}

/// One section row.
final class OutlineItemRow extends OutlineRow {
  final OutlineItem item;

  const OutlineItemRow({required this.item});
}

/// Flat list of rows to render, honouring collapse state and search.
///
/// Searching ([searching] true): every item for which [matches] is true, in
/// list order, no group or sutta headers. Otherwise the tree: every group
/// header, then per open group each sutta's label when it is titled, not
/// collapsed and has items, and its items unless collapsed; an untitled
/// sutta lists its items flat.
///
/// [collapsedSuttas] holds the widgets' key `gi * 1000 + si`.
List<OutlineRow> buildOutlineRows(
  List<OutlineGroup> groups, {
  required Set<int> collapsedGroups,
  required Set<int> collapsedSuttas,
  required bool Function(OutlineItem item) matches,
  required bool searching,
}) {
  final rows = <OutlineRow>[];
  for (var gi = 0; gi < groups.length; gi++) {
    final group = groups[gi];
    if (!searching) {
      rows.add(OutlineGroupRow(index: gi, group: group));
      if (collapsedGroups.contains(gi)) continue;
    }
    for (var si = 0; si < group.suttas.length; si++) {
      final sutta = group.suttas[si];
      if (searching) {
        for (final item in sutta.items) {
          if (matches(item)) rows.add(OutlineItemRow(item: item));
        }
        continue;
      }
      if (collapsedSuttas.contains(gi * 1000 + si)) continue;
      if (sutta.title.isNotEmpty && sutta.items.isNotEmpty) {
        rows.add(
          OutlineSuttaRow(groupIndex: gi, suttaIndex: si, sutta: sutta),
        );
      }
      for (final item in sutta.items) {
        rows.add(OutlineItemRow(item: item));
      }
    }
  }
  return rows;
}

/// The section the reader is inside: the item with the greatest [paraId]
/// at or below [paraId], over all items of all groups. Null when [paraId]
/// is null or above the first item. `sectionEnd` is not read.
OutlineItem? currentOutlineItem(List<OutlineGroup> groups, int? paraId) {
  if (paraId == null) return null;
  OutlineItem? current;
  for (final group in groups) {
    for (final sutta in group.suttas) {
      for (final item in sutta.items) {
        if (item.paraId <= paraId &&
            (current == null || item.paraId > current.paraId)) {
          current = item;
        }
      }
    }
  }
  return current;
}
