/// The reader's position throttle drops a report that comes within 50 ms of
/// the last one. When a fast scroll stops on such a report, the trailing
/// pass must still store the place where it stopped.
library;

import 'package:epitaka/features/reader/providers/reader_provider.dart';
import 'package:epitaka/features/reader/providers/reader_scroll_controller.dart';
import 'package:epitaka/features/reader/providers/reader_tabs_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

class _SeededReaderDataNotifier extends ReaderDataNotifier {
  _SeededReaderDataNotifier(super.ref, super.bookId);

  void seed(List<ParagraphData> paragraphs) => state = ReaderDataState(
    bookId: 'dn1',
    paragraphs: paragraphs,
    isLoaded: true,
    hasMore: false,
  );
}

/// Six paragraphs on screen from [top], each a fifth of the viewport tall.
Iterable<ItemPosition> _from(int top) => [
  for (var k = 0; k < 6; k++)
    ItemPosition(
      index: top + k,
      itemLeadingEdge: k * 0.2,
      itemTrailingEdge: (k + 1) * 0.2,
    ),
];

void main() {
  testWidgets('a report dropped by the throttle is stored by the trailing '
      'pass', (tester) async {
    late WidgetRef ref;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          readerDataProvider.overrideWith(
            (r, bookId) => _SeededReaderDataNotifier(r, bookId),
          ),
        ],
        child: Consumer(
          builder: (context, r, _) {
            ref = r;
            // Watched, so the auto-dispose book stays loaded for the test.
            r.watch(readerDataProvider('dn1'));
            return const SizedBox();
          },
        ),
      ),
    );
    ref
        .read(readerTabsProvider.notifier)
        .openTab(const ReaderTabInfo(bookId: 'dn1', bookName: 'DN'));
    (ref.read(readerDataProvider('dn1').notifier) as _SeededReaderDataNotifier)
        .seed([for (var i = 0; i < 40; i++) ParagraphData(paraId: i + 1)]);
    await tester.pump();

    var now = DateTime(2026);
    final appBarCollapsed = ValueNotifier<bool>(false);
    final scroll = ReaderScrollController(
      ref: ref,
      isMounted: () => true,
      isPhone: () => true,
      viewInsetsBottom: () => 0,
      appBarCollapsed: appBarCollapsed,
      onTtsManualScroll: (_, _, _) {},
      clock: () => now,
    );
    final positions =
        scroll.positionsListenerFor('dn1').itemPositions
            as ValueNotifier<Iterable<ItemPosition>>;
    int? stored() => ref.read(readerTabsProvider).activeTab!.currentParaId;

    positions.value = _from(10);
    expect(stored(), 11, reason: 'the first report is stored');

    // The scroll comes to rest 20 ms later: the throttle drops this report.
    now = now.add(const Duration(milliseconds: 20));
    positions.value = _from(12);
    expect(stored(), 11, reason: 'the throttle dropped the resting report');

    now = now.add(const Duration(milliseconds: 60));
    await tester.pump(const Duration(milliseconds: 60));
    expect(stored(), 13, reason: 'the trailing pass stores the resting place');

    // Flush the debounced reading-history save.
    await tester.pump(const Duration(seconds: 4));
    appBarCollapsed.dispose();
    scroll.dispose();
  });
}
