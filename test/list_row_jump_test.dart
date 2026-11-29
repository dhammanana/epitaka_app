/// Unit tests for `jumpListToRow` — the helper the Contents and Outline
/// lists use to open on the section being read.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import 'package:epitaka/shared/widgets/list_row_jump.dart';

/// Rows of two heights, like real Contents/Outline rows.
double _rowHeight(int index) => index % 7 == 0 ? 60 : 35;

Widget _app({required ItemScrollController controller}) {
  return MaterialApp(
    home: Scaffold(
      body: SizedBox(
        width: 300,
        child: ScrollablePositionedList.builder(
          itemScrollController: controller,
          itemCount: 400,
          itemBuilder: (context, index) => SizedBox(
            height: _rowHeight(index),
            child: Text('Row $index'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  // In the app the helper is called from build, inside a frame, so its
  // post-frame callback fires at that frame's end. Called between frames
  // (as in these tests) the callback needs a scheduled frame to run.
  Future<void> pumpFrame(WidgetTester tester) async {
    tester.binding.scheduleFrame();
    await tester.pumpAndSettle();
  }

  testWidgets('negative rowIndex builds nothing and does not throw', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final controller = ItemScrollController();
    await tester.pumpWidget(_app(controller: controller));
    await tester.pump();

    jumpListToRow(controller, -1);
    await pumpFrame(tester);

    // The list sits at its top: row 0 visible, nothing jumped.
    expect(find.text('Row 350'), findsNothing);
    expect(tester.getRect(find.text('Row 1')).top, greaterThan(0));
  });

  testWidgets('unattached controller prints the [LIST] line', (tester) async {
    final lines = <String>[];
    final original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      lines.add(message ?? '');
    };
    try {
      // A controller never attached to any list.
      final detached = ItemScrollController();
      jumpListToRow(detached, 350);
      await tester.pumpWidget(_app(controller: ItemScrollController()));
      await pumpFrame(tester);
    } finally {
      // The binding's foundation-variable invariant runs before addTearDown,
      // so the override must be restored inside the test body.
      debugPrint = original;
    }

    expect(
      lines.where((l) => l.startsWith('[LIST]')),
      hasLength(1),
      reason: 'one [LIST] line about the unattached controller',
    );
  });

  testWidgets('rowIndex 350 puts row 350 at the list centre', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final controller = ItemScrollController();
    await tester.pumpWidget(_app(controller: controller));
    await tester.pump();

    jumpListToRow(controller, 350);
    await pumpFrame(tester);

    final list = tester.getRect(find.byType(ScrollablePositionedList));
    final row = tester.getRect(find.text('Row 350'));
    expect(row.top, closeTo(list.center.dy, 1.0), reason: 'row centred');
  });

  testWidgets('rowIndex 2 leaves row 2 visible at the top', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final controller = ItemScrollController();
    await tester.pumpWidget(_app(controller: controller));
    await tester.pump();

    jumpListToRow(controller, 2);
    await pumpFrame(tester);

    // Near the top the package clamps; visibility only, no centring.
    final list = tester.getRect(find.byType(ScrollablePositionedList));
    final row = tester.getRect(find.text('Row 2'));
    expect(row.top, greaterThanOrEqualTo(list.top));
    expect(row.bottom, lessThanOrEqualTo(list.bottom));
  });
}
