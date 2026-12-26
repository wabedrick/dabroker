import 'dart:async';
import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/bookings/screens/booking_list_screen.dart';
import 'package:broker_app/features/bookings/screens/host_booking_list_screen.dart';
import 'package:broker_app/features/bookings/screens/booking_detail_screen.dart';
import 'package:broker_app/features/inquiries/screens/owner_inquiry_list_screen.dart';
import 'package:broker_app/features/notifications/screens/notification_screen.dart';
import 'package:broker_app/features/profile/screens/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Client extends Mock implements DioClient {}

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth(User user) : super(AuthState(user: user, isAuthenticated: true));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _user = User(
  id: 1,
  name: 'A property owner with a longer name',
  email: 'owner.with.a.long.address@example.com',
  preferredRole: 'seller',
  status: 'active',
  roles: ['seller', 'host'],
  createdAt: DateTime(2020),
  updatedAt: DateTime(2026),
);
final _booking = Booking(
  id: 1,
  publicId: 'booking-1',
  userId: 1,
  lodgingId: 2,
  checkIn: DateTime(2027, 1, 10),
  checkOut: DateTime(2027, 1, 12),
  guestsCount: 3,
  roomsCount: 2,
  totalPrice: 123.75,
  priceCurrency: 'USD',
  status: 'pending',
  user: _user,
  lodging: const Lodging(
    id: 'stay-2',
    hostId: 1,
    title: 'A peaceful lakeside lodge with a long descriptive name',
    currency: 'UGX',
  ),
);
Map<String, dynamic> _inquiry() => {
  'public_id': 'inquiry-1',
  'status': 'open',
  'created_at': DateTime(2026, 12, 1).toIso8601String(),
  'message': 'I would like to arrange a viewing of this property.',
  'property': <String, dynamic>{
    'id': 'property-1',
    'title': 'A property with a long title in a peaceful Kampala neighbourhood',
  },
  'sender': <String, dynamic>{'id': 1, 'name': _user.name},
  'owner': <String, dynamic>{'id': 2, 'name': 'The other property owner'},
  'messages': <dynamic>[
    <String, dynamic>{
      'public_id': 'message-1',
      'sender_id': 2,
      'message': 'You are welcome to visit tomorrow.',
      'created_at': DateTime(2026, 12, 1).toIso8601String(),
    },
  ],
};

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  late _Client client;
  late List<RequestOptions> requests;
  bool fail = false;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fail = false;
    requests = [];
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
    client = _Client();
    when(() => client.dio).thenReturn(dio);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          if (fail) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
              ),
            );
            return;
          }
          dynamic data = <dynamic>[];
          if (options.path.contains('counters')) {
            data = <String, dynamic>{};
          } else if (options.path == '/bookings' ||
              options.path == '/host/bookings') {
            data = [_booking.toJson()];
          } else if (options.path == '/inquiries' ||
              options.path == '/owner/inquiries') {
            data = [_inquiry()];
          }
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: <String, dynamic>{'data': data},
            ),
          );
        },
      ),
    );
  });
  Future<void> open(
    WidgetTester tester,
    Widget screen,
    Brightness brightness,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          dioClientProvider.overrideWithValue(client),
          authStateProvider.overrideWith((ref) => _Auth(_user)),
          sharedPreferencesProvider.overrideWithValue(preferences),
        ],
        child: MaterialApp(
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.teal,
              brightness: brightness,
            ),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: screen,
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pumpAndSettle();
  }

  for (final brightness in Brightness.values) {
    testWidgets(
      'booking and reservation cards fit $brightness with the recorded currency',
      (tester) async {
        await open(tester, const BookingListScreen(), brightness);
        expect(find.text('USD 123.75'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await open(tester, const HostBookingListScreen(), brightness);
        expect(find.text('Confirm'), findsOneWidget);
        expect(find.text('Reject'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets(
      'inquiry names and notifications fit $brightness without duplicated category controls',
      (tester) async {
        await open(tester, const OwnerInquiryListScreen(), brightness);
        expect(find.text('The other property owner'), findsOneWidget);
        expect(find.text(_user.name), findsNothing);
        expect(tester.takeException(), isNull);
        await open(tester, const NotificationScreen(), brightness);
        expect(find.text('Activity'), findsOneWidget);
        expect(find.text('My chats'), findsOneWidget);
        expect(tester.takeException(), isNull);
        // Six tabs scroll horizontally on narrow screens.
        await tester.ensureVisible(find.text('My chats'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('My chats'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Chat: A property'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets(
      'profile retains marketplace, owner and appearance actions in $brightness',
      (tester) async {
        await open(tester, const ProfileScreen(), brightness);
        await tester.scrollUntilVisible(
          find.text('Auctions'),
          250,
          scrollable: find
              .byWidgetPredicate(
                (widget) =>
                    widget is Scrollable &&
                    widget.axisDirection == AxisDirection.down,
              )
              .first,
        );
        await tester.pumpAndSettle();
        expect(find.text('Auctions'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('My owner verification'),
          250,
          scrollable: find
              .byWidgetPredicate(
                (widget) =>
                    widget is Scrollable &&
                    widget.axisDirection == AxisDirection.down,
              )
              .first,
        );
        await tester.pumpAndSettle();
        expect(find.text('My owner verification'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'booking detail displays the server total without an invented service charge',
    (tester) async {
      await open(
        tester,
        BookingDetailScreen(booking: _booking),
        Brightness.light,
      );
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -1900),
      );
      await tester.pumpAndSettle();
      expect(find.text('USD 123.75'), findsOneWidget);
      expect(find.textContaining('10%'), findsNothing);
      expect(find.text('Total (USD)'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('a failed booking list can retry without losing the screen', (
    tester,
  ) async {
    fail = true;
    await open(tester, const BookingListScreen(), Brightness.dark);
    expect(find.text('Could not load bookings'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Retry'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pumpAndSettle();
    expect(find.text('USD 123.75'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
