import 'package:epitaka/features/mcp/widgets/mcp_connect_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> openSheet(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showMcpConnectSheet(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('lists clients in a dropdown, not a flat grid', (tester) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await openSheet(tester);

    expect(find.text('Connect an AI app'), findsOneWidget);
    expect(find.text('Server is off'), findsOneWidget);
    expect(find.text('Claude Desktop'), findsWidgets);

    await tester.tap(find.text('Claude Desktop').first);
    await tester.pumpAndSettle();

    expect(find.text('ChatGPT'), findsOneWidget);
    expect(find.text('VS Code'), findsOneWidget);
    expect(find.text('Cherry Studio'), findsOneWidget);

    await tester.tap(find.text('ChatGPT'));
    await tester.pumpAndSettle();

    expect(find.text('Copy tunnel steps'), findsOneWidget);
    expect(find.text('One-click'), findsNothing);
  });
}
