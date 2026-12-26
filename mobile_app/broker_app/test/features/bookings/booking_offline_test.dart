import 'dart:convert';

import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/security/biometric_service.dart';
import 'package:broker_app/core/storage/offline_vault.dart';
import 'package:broker_app/core/storage/storage_service.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_decision_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_provider.dart';
import 'package:broker_app/features/bookings/providers/saved_bookings_lock.dart';
import 'package:broker_app/features/bookings/repositories/saved_bookings.dart';
import 'package:broker_app/features/bookings/screens/booking_detail_screen.dart';
import 'package:broker_app/features/bookings/screens/booking_list_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/routed_app.dart';

const _storage = FlutterSecureStorage();

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth(int id)
    : super(
        AuthState(
          isAuthenticated: true,
          user: User(
            id: id,
            name: 'Account $id',
            preferredRole: 'buyer',
            status: 'active',
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
        ),
      );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The phone's own fingerprint, face or PIN check.
class _Phone extends Fake implements BiometricService {
  OwnerCheck answer = OwnerCheck.confirmed;
  int asked = 0;
  @override
  Future<OwnerCheck> confirmOwner(String reason) async {
    asked++;
    return answer;
  }
}

class _LocalAuth extends Mock implements LocalAuthentication {}

/// Answers like the API. A null [failure] is a working connection, 0 is no
/// connection, and anything else is that HTTP status.
class _Server implements DioClient {
  _Server() {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          methods.add(options.method);
          final status = failure;
          if (status != null) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: status == 0
                    ? DioExceptionType.connectionError
                    : DioExceptionType.badResponse,
                response: status == 0
                    ? null
                    : Response(requestOptions: options, statusCode: status),
              ),
            );
            return;
          }
          final list = options.path.endsWith('/bookings');
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: list
                  ? {
                      'data': rows,
                      'meta': {'current_page': 1, 'last_page': 1},
                    }
                  : {'data': rows.first},
            ),
          );
        },
      ),
    );
  }
  int? failure;
  List<Map<String, dynamic>> rows = [_row()];
  final methods = <String>[];
  @override
  final Dio dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _row({
  String id = 'trip-1',
  int guest = 2,
  String status = 'confirmed',
  String checkIn = '2027-01-10',
  String checkOut = '2027-01-12',
  String createdAt = '2026-12-01T10:00:00Z',
}) => {
  'id': 41,
  'public_id': id,
  'user_id': guest,
  'lodging_id': 7,
  'status': status,
  'check_in': checkIn,
  'check_out': checkOut,
  'guests_count': 2,
  'rooms_count': 1,
  'total_price': 123.75,
  'price_currency': 'USD',
  'notes': 'Late arrival',
  'created_at': createdAt,
  'lodging': <String, dynamic>{
    'id': 'stay',
    'host_id': 1,
    'title': 'A peaceful Kampala stay',
    'address': '12 Garden Road',
    'description': 'A long description',
    'host': <String, dynamic>{'id': 1, 'name': 'Host', 'is_superhost': false},
  },
  'lodging_room': <String, dynamic>{'id': 'room-1', 'name': 'Garden suite'},
  'user': <String, dynamic>{
    'id': guest,
    'name': 'Guest',
    'email': 'guest@example.test',
    'preferred_role': 'buyer',
    'status': 'active',
    'created_at': '2026-01-01T00:00:00Z',
    'updated_at': '2026-01-01T00:00:00Z',
  },
};

Booking _booking({
  String id = 'trip-1',
  int guest = 2,
  String status = 'confirmed',
  String checkOut = '2027-01-12',
  String createdAt = '2026-12-01T10:00:00Z',
}) => Booking.fromJson(
  _row(
    id: id,
    guest: guest,
    status: status,
    checkOut: checkOut,
    createdAt: createdAt,
  ),
);

Future<List<String>> _savedIds(int account) async => [
  for (final saved in await SavedBookings(account).all())
    saved.booking.publicId,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Server server;
  late _Phone phone;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'auth_token': 'session'});
    server = _Server();
    phone = _Phone();
  });

  group('saved copies', () {
    test(
      'survive a restart with what a traveller needs, and no more',
      () async {
        final at = DateTime.utc(2026, 12, 20, 8);
        await SavedBookings(2, now: () => at).save([_booking()]);

        final saved = (await SavedBookings(2).find('trip-1'))!;
        expect(saved.savedAt, at);
        final trip = saved.booking;
        expect(trip.checkIn, DateTime(2027, 1, 10));
        expect(trip.checkOut, DateTime(2027, 1, 12));
        expect(trip.status, 'confirmed');
        expect(trip.totalPrice, 123.75);
        expect(trip.notes, 'Late arrival');
        expect(trip.lodging!.title, 'A peaceful Kampala stay');
        expect(trip.lodging!.address, '12 Garden Road');
        expect(trip.lodging!.host!.name, 'Host');
        expect(trip.lodgingRoom!.name, 'Garden suite');

        final raw = (await _storage.read(key: OfflineVault.bookingsKey))!;
        expect(raw, isNot(contains('guest@example.test')));
        expect(raw, isNot(contains('A long description')));
      },
    );

    test('never include another person\'s reservation', () async {
      await SavedBookings(1).save([_booking()]);
      expect(await _storage.read(key: OfflineVault.bookingsKey), isNull);
    });

    test('are invisible to, and replaced by, another account', () async {
      await SavedBookings(2).save([_booking()]);
      expect(await _savedIds(3), isEmpty);
      await SavedBookings(3).save([_booking(id: 'other', guest: 3)]);
      expect(await _savedIds(3), ['other']);
      expect(await _savedIds(2), isEmpty);
    });

    test('update in place, and a complete list drops missing trips', () async {
      final store = SavedBookings(2);
      await store.save([_booking(), _booking(id: 'trip-2')]);
      await store.save([_booking(status: 'cancelled')]);
      expect((await store.find('trip-1'))!.booking.status, 'cancelled');
      expect(await _savedIds(2), hasLength(2));
      await store.save([_booking(id: 'trip-2')], complete: true);
      expect(await _savedIds(2), ['trip-2']);
      await store.save([], complete: true);
      expect(await _savedIds(2), isEmpty);
    });

    test('are capped, keeping upcoming stays before past ones', () async {
      await SavedBookings(2, now: () => DateTime(2027, 1, 12, 18)).save([
        for (var i = 0; i < 30; i++)
          _booking(
            id: 'past-$i',
            checkOut: '2026-12-30',
            createdAt: '2026-12-15T10:00:00Z',
          ),
        _booking(id: 'leaving-today', createdAt: '2026-01-01T10:00:00Z'),
      ]);
      final ids = await _savedIds(2);
      expect(ids, hasLength(SavedBookings.maxSaved));
      expect(ids.last, 'leaving-today');
    });

    test('stop being readable when a sign-in would have ended', () async {
      final saved = DateTime.utc(2026, 12, 1);
      await SavedBookings(2, now: () => saved).save([_booking()]);
      Future<int> after(int days) async => (await SavedBookings(
        2,
        now: () => saved.add(Duration(days: days)),
      ).all()).length;
      expect(await after(29), 1);
      expect(await after(30), 0);
    });

    test('ignore unreadable data and recover on the next save', () async {
      for (final bad in ['not json', '[]', '{"account":2,"items":[{}]}']) {
        await _storage.write(key: OfflineVault.bookingsKey, value: bad);
        expect(await _savedIds(2), isEmpty);
        await SavedBookings(2).save([_booking()]);
        expect(await _savedIds(2), ['trip-1']);
      }
    });

    test(
      'are erased with the session, even by a save already running',
      () async {
        SharedPreferences.setMockInitialValues({});
        final session = StorageService(await SharedPreferences.getInstance());
        final running = SavedBookings(2).save([_booking()]);
        await session.clearAuthToken();
        await session.clearUser();
        await running;
        expect(await _storage.read(key: OfflineVault.bookingsKey), isNull);
        // An answer that arrives after signing out is not kept either.
        await SavedBookings(2).save([_booking()]);
        expect(await _storage.read(key: OfflineVault.bookingsKey), isNull);
      },
    );
  });

  ProviderContainer container({int account = 2}) {
    final result = ProviderContainer(
      overrides: [
        authStateProvider.overrideWith((_) => _Auth(account)),
        dioClientProvider.overrideWithValue(server),
        biometricServiceProvider.overrideWithValue(phone),
      ],
    );
    addTearDown(result.dispose);
    return result;
  }

  test('loading trips saves them, loading reservations does not', () async {
    final host = container(account: 1);
    host.listen(hostBookingsProvider, (_, _) {});
    await pumpEventQueue();
    expect(host.read(hostBookingsProvider).items, hasLength(1));
    expect(await _storage.read(key: OfflineVault.bookingsKey), isNull);

    container().listen(myBookingsProvider, (_, _) {});
    await pumpEventQueue();
    expect(await _savedIds(2), ['trip-1']);
  });

  test('a booking the server no longer allows is removed', () async {
    for (final status in [403, 404]) {
      await SavedBookings(2).save([_booking(), _booking(id: 'trip-2')]);
      server.failure = status;
      final c = container();
      c.listen(bookingRecordProvider('trip-1'), (_, _) {});
      await pumpEventQueue();
      expect(await _savedIds(2), ['trip-2'], reason: '$status');
    }
  });

  test('a server fault keeps the saved list, a refusal hides it', () async {
    await SavedBookings(2).save([_booking()]);
    for (final (status, shown) in [(0, 1), (503, 1), (403, 0)]) {
      server.failure = status;
      final c = container();
      c.listen(myBookingsProvider, (_, _) {});
      await c.read(savedBookingsLockProvider.notifier).unlock();
      await pumpEventQueue();
      final state = c.read(myBookingsProvider);
      expect(state.items, hasLength(shown), reason: '$status');
      expect(state.savedAt, shown == 1 ? isNotNull : isNull);
      expect(state.failed, isTrue);
      expect(state.loading || state.refreshing, isFalse);
    }
  });

  test('a decision never relies on a saved copy', () async {
    await SavedBookings(2).save([_booking()]);
    server.failure = 0;
    final c = container();
    c.listen(bookingDecisionProvider('trip-1'), (_, _) {});
    var asked = false;
    final result = await c
        .read(bookingDecisionProvider('trip-1').notifier)
        .decide('cancelled', (_) async => asked = true);
    expect(result, isNull);
    expect(asked, isFalse);
    expect(server.methods, isNot(contains('PUT')));
  });

  Future<void> open(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          startRouterAt(screen),
          authStateProvider.overrideWith((_) => _Auth(2)),
          dioClientProvider.overrideWithValue(server),
          biometricServiceProvider.overrideWithValue(phone),
        ],
        child: const RoutedTestApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('trips and their details open offline after a restart', (
    tester,
  ) async {
    await SavedBookings(2).save([_booking()]);
    server.failure = 0;

    await open(tester, const BookingListScreen());
    expect(find.text('A peaceful Kampala stay'), findsNothing);
    await tester.tap(find.text('Unlock saved trips'));
    await tester.pumpAndSettle();
    expect(find.text('A peaceful Kampala stay'), findsOneWidget);
    expect(find.textContaining('were saved on this phone'), findsOneWidget);

    await open(tester, const BookingDetailLoader(bookingId: 'trip-1'));
    expect(find.text('12 Garden Road'), findsNothing);
    await tester.tap(find.text('Unlock saved trips'));
    await tester.pumpAndSettle();
    expect(find.text('CONFIRMED'), findsOneWidget);
    expect(find.text('12 Garden Road'), findsOneWidget);
    expect(find.text('Room: Garden suite'), findsOneWidget);
    expect(find.textContaining('details were saved on'), findsOneWidget);
    final cancel = find.ancestor(
      of: find.text('Cancel Booking'),
      matching: find.bySubtype<ButtonStyleButton>(),
    );
    expect(tester.widget<ButtonStyleButton>(cancel).onPressed, isNull);

    // Back online, the current record replaces the saved one.
    server.failure = null;
    server.rows = [_row(status: 'cancelled')];
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('CONFIRMED'), findsNothing);
    expect(find.textContaining('details were saved on'), findsNothing);
    final raw = await _storage.read(key: OfflineVault.bookingsKey);
    expect(
      ((jsonDecode(raw!) as Map)['items'] as List).single['booking']['status'],
      'cancelled',
    );
  });

  void leaveAndReturn(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  testWidgets('leaving the app locks the list and an opened trip again', (
    tester,
  ) async {
    await SavedBookings(2).save([_booking()]);
    server.failure = 0;
    await open(tester, const BookingListScreen());
    await tester.tap(find.text('Unlock saved trips'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A peaceful Kampala stay'));
    await tester.pumpAndSettle();
    expect(find.text('12 Garden Road'), findsOneWidget);
    expect(phone.asked, 1);

    phone.answer = OwnerCheck.notConfirmed;
    leaveAndReturn(tester);
    await tester.pumpAndSettle();
    expect(find.text('12 Garden Road', skipOffstage: false), findsNothing);
    expect(
      find.text('A peaceful Kampala stay', skipOffstage: false),
      findsNothing,
    );
    await tester.tap(find.text('Unlock saved trips'));
    await tester.pumpAndSettle();
    expect(phone.asked, 2);
    expect(find.text('12 Garden Road'), findsNothing);
  });

  testWidgets('a phone without a screen lock never shows saved trips', (
    tester,
  ) async {
    await SavedBookings(2).save([_booking()]);
    server.failure = 0;
    phone.answer = OwnerCheck.noScreenLock;
    await open(tester, const BookingListScreen());
    await tester.tap(find.text('Unlock saved trips'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Set a screen lock'), findsOneWidget);
    expect(find.text('A peaceful Kampala stay'), findsNothing);
  });

  testWidgets('online trips need no unlocking', (tester) async {
    await SavedBookings(2).save([_booking()]);
    await open(tester, const BookingListScreen());
    expect(find.text('A peaceful Kampala stay'), findsOneWidget);
    expect(find.text('Unlock saved trips'), findsNothing);
    expect(phone.asked, 0);
  });

  test('only a clear success from the phone counts as its owner', () async {
    final device = _LocalAuth();
    final service = BiometricService(device);
    Future<OwnerCheck> check(Future<bool> Function() answer) {
      when(
        () =>
            device.authenticate(localizedReason: any(named: 'localizedReason')),
      ).thenAnswer((_) => answer());
      return service.confirmOwner('test');
    }

    expect(await check(() async => true), OwnerCheck.confirmed);
    expect(await check(() async => false), OwnerCheck.notConfirmed);
    expect(
      await check(() async => throw Exception('broken')),
      OwnerCheck.notConfirmed,
    );
    for (final code in LocalAuthExceptionCode.values) {
      expect(
        await check(() async => throw LocalAuthException(code: code)),
        code == LocalAuthExceptionCode.noCredentialsSet
            ? OwnerCheck.noScreenLock
            : OwnerCheck.notConfirmed,
      );
    }
  });

  testWidgets('a refused or never saved booking shows the error', (
    tester,
  ) async {
    server.failure = 0;
    await open(tester, const BookingDetailLoader(bookingId: 'trip-1'));
    expect(find.text('Could not open this booking'), findsOneWidget);

    await SavedBookings(2).save([_booking()]);
    server.failure = 404;
    await open(tester, const BookingDetailLoader(bookingId: 'trip-1'));
    expect(find.text('This booking is no longer available.'), findsOneWidget);
    expect(find.text('CONFIRMED'), findsNothing);
  });
}
