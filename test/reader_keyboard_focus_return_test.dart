// Closing the desktop Vīmaṃsā panel must give the keyboard back to the
// reader: the closed panel stays built in the same stack and keeps its focus.
library;

import 'package:epitaka/features/reader/widgets/reader_keyboard_navigation.dart';
import 'package:epitaka/shared/providers/vimamsa_panel_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('closing the panel moves the focus into the reader', (
    tester,
  ) async {
    final hiddenBox = FocusNode();
    addTearDown(hiddenBox.dispose);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const Expanded(
                  child: ReaderKeyboardNavigation(child: SizedBox.expand()),
                ),
                // Stands for the typing box of the hidden chat panel.
                TextField(focusNode: hiddenBox),
              ],
            ),
          ),
        ),
      ),
    );

    container.read(vimamsaOpenProvider.notifier).open();
    await tester.pump();
    hiddenBox.requestFocus();
    await tester.pump();
    expect(hiddenBox.hasFocus, isTrue);

    container.read(vimamsaOpenProvider.notifier).close();
    await tester.pump();
    await tester.pump();

    expect(hiddenBox.hasFocus, isFalse);
    final reader = find.byType(ReaderKeyboardNavigation);
    final inReader = FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<ReaderKeyboardNavigation>();
    expect(reader, findsOneWidget);
    expect(inReader, isNotNull);
  });
}
