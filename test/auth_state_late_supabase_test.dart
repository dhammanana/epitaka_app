import 'dart:convert';

import 'package:epitaka/core/utils/app_initializer.dart';
import 'package:epitaka/features/annotations/providers/annotations_provider.dart';
import 'package:epitaka/features/annotations/services/auth_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show GoTrueClient;

void main() {
  final auth = AuthService.instance;

  setUp(auth.resetSupabaseStartedForTest);
  // AuthService is a singleton and `just test` runs many files in one process:
  // leave it as a fresh start would.
  tearDown(() {
    auth.authClientForTest = null;
    auth.resetSupabaseStartedForTest();
  });

  // The app reads the sign-in state at its first frame, before Supabase has
  // finished starting. The state must still follow Supabase afterwards.
  test('a sign-in state read before Supabase is ready follows it once it is',
      () async {
    final client = GoTrueClient(
      url: 'http://localhost:1',
      autoRefreshToken: false,
    );
    var ready = false;
    auth.authClientForTest =
        () => ready ? client : throw StateError('Supabase not initialised');

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final seen = <AuthStatus>[];
    container.listen<AsyncValue<AuthState>>(
      authProvider,
      (_, next) => next.whenData((s) => seen.add(s.status)),
      fireImmediately: true,
    );
    await Future<void>.delayed(Duration.zero);

    ready = true;
    auth.markSupabaseStarted();
    final expiresAt = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600;
    await client.recoverSession(jsonEncode({
      'access_token': 'a',
      'refresh_token': 'r',
      'token_type': 'bearer',
      'expires_in': 3600,
      'expires_at': expiresAt,
      'user': {
        'id': 'u1',
        'aud': 'authenticated',
        'app_metadata': <String, dynamic>{},
        'user_metadata': <String, dynamic>{},
        'created_at': '2026-12-09T00:00:00Z',
      },
    }));
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(seen.isNotEmpty ? seen.last : null, AuthStatus.signedIn);
  });

  // Covers only the skip branch of initSupabaseOnce. The call at the end of the
  // real init cannot run here, because it starts Supabase; the live sign-in
  // check covers it. The test above calls markSupabaseStarted itself.
  test('the start-up code marks Supabase as started when init is skipped',
      () async {
    AppInitializer.skipSupabaseInit = true;
    addTearDown(() => AppInitializer.skipSupabaseInit = false);
    expect(auth.supabaseStarted, isFalse);

    await AppInitializer.instance.initSupabaseOnce();

    expect(auth.supabaseStarted, isTrue);
  });

  test('a state read before Supabase is ready starts on unknown', () async {
    auth.authClientForTest = () => throw StateError('Supabase not initialised');
    final first = await auth.authStateChanges().first;
    expect(first.status, AuthStatus.unknown);
  });
}
