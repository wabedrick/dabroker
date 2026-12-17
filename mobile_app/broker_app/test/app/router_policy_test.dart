import 'package:broker_app/app/router_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String? go(
    String location, {
    bool signedIn = false,
    bool signedOut = false,
  }) => redirectFor(
    location: Uri.parse(location),
    signedIn: signedIn,
    signedOutSinceLastCheck: signedOut,
  );

  test('guests can stay anywhere that is not account-only', () {
    expect(go('/'), isNull);
    expect(go('/welcome'), isNull);
    expect(go('/login'), isNull);
  });

  test('signing out or an expired session returns to Welcome', () {
    expect(go('/', signedOut: true), '/welcome');
    expect(go('/login', signedOut: true), '/welcome');
    expect(go('/welcome', signedOut: true), isNull, reason: 'no loop');
  });

  test('a sign-out notice is ignored if the account signed in again', () {
    expect(go('/', signedIn: true, signedOut: true), isNull);
  });

  test('signed-in accounts skip the signed-out screens', () {
    expect(go('/welcome', signedIn: true), '/');
    expect(go('/login', signedIn: true), '/');
    expect(go('/', signedIn: true), isNull);
  });

  test('signing in continues to the linked page but never off-site', () {
    expect(go('/login?from=%2Fbookings%2F7', signedIn: true), '/bookings/7');
    expect(go('/login?from=%2F%2Fevil.example', signedIn: true), '/');
    expect(go('/login?from=https%3A%2F%2Fevil.example', signedIn: true), '/');
  });
}
