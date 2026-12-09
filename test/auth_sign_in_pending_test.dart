import 'package:epitaka/features/annotations/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final auth = AuthService.instance;

  tearDown(auth.clearSignInPending);

  test('no sign-in waits at first', () {
    expect(auth.signInPending, isFalse);
  });

  test('a sign-in waits once the browser flow has started', () {
    auth.markSignInStarted();
    expect(auth.signInPending, isTrue);
  });

  test('a sign-in that started 11 minutes ago no longer waits', () {
    auth.signInStartedAt =
        DateTime.now().subtract(const Duration(minutes: 11));
    expect(auth.signInPending, isFalse);
  });

  test('a sign-in that started 9 minutes ago still waits', () {
    auth.signInStartedAt = DateTime.now().subtract(const Duration(minutes: 9));
    expect(auth.signInPending, isTrue);
  });

  test('clearing ends the wait', () {
    auth.markSignInStarted();
    auth.clearSignInPending();
    expect(auth.signInPending, isFalse);
  });
}
