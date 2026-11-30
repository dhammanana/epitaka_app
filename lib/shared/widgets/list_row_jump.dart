import 'package:flutter/widgets.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

/// Jump a `ScrollablePositionedList` so that row [rowIndex] sits at the
/// list's centre (`alignment: 0.5`).
///
/// Used by the Contents and Outline lists to open on the section being read.
/// The jump is posted as a frame callback so it can be called from `build`:
/// by the time it runs, the list is built and the controller attached.
///
/// Negative indexes are ignored. An unattached controller prints one
/// `[LIST]` debug line and returns: the jump is dropped, not retried (the
/// callers clear their jump-due flag before calling). In practice the
/// controller is attached by the time the frame callback runs.
void jumpListToRow(ItemScrollController controller, int rowIndex) {
  if (rowIndex < 0) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!controller.isAttached) {
      debugPrint('[LIST] jump to row $rowIndex skipped: list not mounted');
      return;
    }
    // jumpTo, never scrollTo: synchronous, no duration, and it does not
    // start the package's two-list transition.
    controller.jumpTo(index: rowIndex, alignment: 0.5);
  });
}
