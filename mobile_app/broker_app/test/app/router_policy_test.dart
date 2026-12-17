import 'package:broker_app/app/router_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String? go(
    String location, {
    bool signedIn = false,
    bool signedOut = false,
    bool restored = true,
    bool staff = false,
  }) => redirectFor(
    location: Uri.parse(location),
    signedIn: signedIn,
    signedOutSinceLastCheck: signedOut,
    sessionRestored: restored,
    isStaff: staff,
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

  test('links wait on the splash screen until the session is restored', () {
    expect(
      go('/properties/7', restored: false),
      '/splash?from=%2Fproperties%2F7',
    );
    expect(go('/splash', restored: false), isNull);
  });

  test('account pages ask signed-out users to sign in, then return', () {
    for (final path in [
      '/bookings/7',
      '/bookings/7/chat',
      '/chats/9',
      '/notifications',
      '/saved',
    ]) {
      expect(go(path), '/login?from=${Uri.encodeQueryComponent(path)}');
      expect(go(path, signedIn: true), isNull);
    }
  });

  test('browsing pages stay open to guests', () {
    for (final path in [
      '/properties/7',
      '/properties/7/auctions',
      '/lodgings/3',
      '/auctions',
      '/auctions/5',
    ]) {
      expect(go(path), isNull, reason: path);
    }
  });

  test('links keep only their in-app path and query', () {
    expect(
      go('brokerapp://open/properties/7?tab=photos', restored: false),
      '/splash?from=%2Fproperties%2F7%3Ftab%3Dphotos',
    );
    expect(go('brokerapp://open/bookings/7'), '/login?from=%2Fbookings%2F7');
  });

  test('owner, host, marketplace and profile pages need an account', () {
    for (final path in [
      '/owner',
      '/owner/properties/7/edit',
      '/owner/properties/7/rooms',
      '/owner/inquiries',
      '/host/lodgings/3/rooms',
      '/host/reservations',
      '/marketplace/billing',
      '/marketplace/organizations/o1/members',
      '/profile/edit',
      '/bookings',
    ]) {
      expect(go(path), startsWith('/login?from='), reason: path);
      expect(go(path, signedIn: true), isNull, reason: path);
    }
  });

  test('comparison and the lodging map stay open to guests', () {
    expect(go('/compare?left=1&right=2'), isNull);
    expect(go('/lodgings/map'), isNull);
  });

  test('admin pages are for staff; other accounts go home', () {
    for (final path in [
      '/admin',
      '/admin/review?property=7',
      '/admin/deletions',
      '/admin/users',
    ]) {
      expect(go(path), startsWith('/login?from='), reason: 'signed out');
      expect(go(path, signedIn: true), '/', reason: 'not staff');
      expect(go(path, signedIn: true, staff: true), isNull, reason: path);
    }
    expect(go('/administrator', signedIn: true), isNull, reason: 'prefix');
  });
}
