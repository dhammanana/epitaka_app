import 'dart:async';

import 'package:epitaka/core/utils/app_localizations.dart';
import 'package:epitaka/features/annotations/providers/annotations_provider.dart';
import 'package:epitaka/features/annotations/services/auth_service.dart';
import 'package:epitaka/features/annotations/widgets/account_sync_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late StreamController<AuthState> events;
  const message = 'Signed in. You can close the browser tab.';

  setUp(() {
    events = StreamController<AuthState>();
    AuthService.instance.browserSignInWaiting = false;
  });
  tearDown(() {
    AuthService.instance.browserSignInWaiting = false;
    return events.close();
  });

  Future<void> pumpTile(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authProvider.overrideWith((ref) => events.stream)],
        child: MaterialApp(
          locale: Locale('en'),
          supportedLocales: AppLocalizationsDelegate.supportedLocales,
          localizationsDelegates: const [
            AppLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Scaffold(body: AccountSyncTile()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  const signedOut = AuthState(status: AuthStatus.signedOut);
  const signedIn = AuthState(status: AuthStatus.signedIn);

  Future<void> emit(WidgetTester tester, AuthState state) async {
    events.add(state);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
  }

  testWidgets('a browser sign-in that finishes says the tab can be closed',
      (tester) async {
    await pumpTile(tester);
    await emit(tester, signedOut);
    AuthService.instance.browserSignInWaiting = true;

    await emit(tester, signedIn);

    expect(find.text(message), findsOneWidget);
    expect(AuthService.instance.browserSignInWaiting, isFalse);
  });

  testWidgets('a saved sign-in restored at start says nothing', (tester) async {
    await pumpTile(tester);

    await emit(tester, signedIn);

    expect(find.text(message), findsNothing);
  });

  testWidgets('the message stays until it is closed, and closing hides it',
      (tester) async {
    await pumpTile(tester);
    await emit(tester, signedOut);
    AuthService.instance.browserSignInWaiting = true;
    await emit(tester, signedIn);
    // A snack bar would be gone after a few seconds.
    await tester.pump(const Duration(seconds: 30));
    expect(find.text(message), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();

    expect(find.text(message), findsNothing);
  });

  testWidgets('a later refresh of the same sign-in does not bring it back',
      (tester) async {
    await pumpTile(tester);
    await emit(tester, signedOut);
    AuthService.instance.browserSignInWaiting = true;
    await emit(tester, signedIn);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();

    await emit(tester, signedIn);

    expect(find.text(message), findsNothing);
  });

  testWidgets('signing out hides the message', (tester) async {
    await pumpTile(tester);
    await emit(tester, signedOut);
    AuthService.instance.browserSignInWaiting = true;
    await emit(tester, signedIn);
    expect(find.text(message), findsOneWidget);

    await emit(tester, signedOut);

    expect(find.text(message), findsNothing);
  });
}
