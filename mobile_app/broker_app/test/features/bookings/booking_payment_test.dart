import 'dart:async';

import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/booking.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/bookings/providers/booking_payment_provider.dart';
import 'package:broker_app/features/bookings/repositories/booking_api_client.dart';
import 'package:broker_app/features/bookings/repositories/booking_repository.dart';
import 'package:broker_app/features/bookings/screens/booking_detail_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/routed_app.dart';

const _page = 'https://checkout.flutterwave.com/v3/hosted/pay/flwlnk-1';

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

class _Server implements DioClient {
  _Server() {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add('${options.method} ${options.path}');
          final status = failure;
          if (status != null && options.method == 'POST') {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.badResponse,
                response: Response(
                  requestOptions: options,
                  statusCode: status,
                  data: {'message': 'This booking cannot be paid online.'},
                ),
              ),
            );
            return;
          }
          final data = switch (options.path) {
            final path when path.endsWith('/payment') => {
              ...payment!,
              'checkout_url': checkoutUrl,
            },
            final path when path.endsWith('/verify') => payment,
            _ => _row(payment),
          };
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {'data': data},
            ),
          );
        },
      ),
    );
  }
  Map<String, dynamic>? payment = {
    'status': 'unpaid',
    'can_pay': true,
    'test': true,
  };
  String? checkoutUrl = _page;
  int? failure;
  final requests = <String>[];
  @override
  final Dio dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _row(Map<String, dynamic>? payment) => {
  'id': 41,
  'public_id': 'trip-1',
  'user_id': 2,
  'lodging_id': 7,
  'status': 'confirmed',
  'check_in': '2027-01-10',
  'check_out': '2027-01-12',
  'guests_count': 2,
  'rooms_count': 1,
  'total_price': 150000,
  'price_currency': 'UGX',
  'payment': payment,
  'lodging': <String, dynamic>{
    'id': 'stay',
    'host_id': 1,
    'title': 'A peaceful Kampala stay',
    'host': <String, dynamic>{'id': 1, 'name': 'Host', 'is_superhost': false},
  },
};

void main() {
  late _Server server;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    server = _Server();
  });

  group('paying', () {
    late BookingPaymentNotifier payment;
    late int changes;
    late List<Uri> opened;

    setUp(() {
      changes = 0;
      opened = [];
      payment = BookingPaymentNotifier(
        BookingRepository(BookingApiClient(server.dio)),
        'trip-1',
        onChanged: () => changes++,
      );
    });
    tearDown(() => payment.dispose());

    Future<bool> show(Uri page) async {
      opened.add(page);
      return true;
    }

    test('opens the page and believes only the server afterwards', () async {
      await payment.pay(show);
      expect(opened, [Uri.parse(_page)]);
      expect(payment.state.step, PaymentStep.waiting);

      // Back without paying.
      await payment.returned();
      expect(payment.state.notFound, isTrue);
      expect(changes, 0);

      server.payment = {'status': 'paid', 'can_pay': false, 'test': true};
      await payment.check();
      expect(payment.state.notFound, isFalse);
      expect(changes, 1);
    });

    test('never opens a page outside Flutterwave', () async {
      for (final url in [
        'http://checkout.flutterwave.com/pay',
        'https://checkout.flutterwave.com.evil.test/pay',
        'https://evilflutterwave.com/pay',
        'javascript:alert(1)',
      ]) {
        server.checkoutUrl = url;
        await payment.pay(show);
        expect(payment.state.error, isNotNull, reason: url);
      }
      expect(opened, isEmpty);
    });

    test('an already paid booking refreshes instead of charging', () async {
      server.checkoutUrl = null;
      server.payment = {'status': 'paid', 'can_pay': false, 'test': true};
      await payment.pay(show);
      expect(opened, isEmpty);
      expect(changes, 1);
    });

    test('two taps open one page', () async {
      final shown = Completer<bool>();
      final first = payment.pay((page) {
        opened.add(page);
        return shown.future;
      });
      await payment.pay(show);
      shown.complete(true);
      await first;
      expect(opened, hasLength(1));
      expect(server.requests, ['POST /bookings/trip-1/payment']);
    });

    test('a refusal or a missing browser can be retried', () async {
      server.failure = 409;
      await payment.pay(show);
      expect('${payment.state.error}', contains('cannot be paid online'));
      server.failure = null;
      await payment.pay((_) async => false);
      expect(payment.state.error, isNotNull);
      await payment.pay(show);
      expect(payment.state.step, PaymentStep.waiting);
    });

    test('returning to the app checks only after opening a page', () async {
      await payment.returned();
      expect(server.requests, isEmpty);
    });
  });

  Future<void> open(WidgetTester tester, {int account = 2}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          startRouterAt(
            BookingDetailScreen(
              booking: Booking.fromJson(_row(server.payment)),
              isHost: account == 1,
            ),
          ),
          authStateProvider.overrideWith((_) => _Auth(account)),
          dioClientProvider.overrideWithValue(server),
        ],
        child: const RoutedTestApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a guest sees the exact amount and that it is a test', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Pay UGX 150,000'), findsOneWidget);
    expect(find.textContaining('No real money is taken'), findsOneWidget);
  });

  testWidgets('coming back to the app shows a completed payment', (
    tester,
  ) async {
    await open(tester);
    final context = tester.element(find.byType(BookingDetailScreen));
    unawaited(
      ProviderScope.containerOf(
        context,
      ).read(bookingPaymentProvider('trip-1').notifier).pay((_) async => true),
    );
    await tester.pumpAndSettle();
    expect(find.text('I have paid. Check again'), findsOneWidget);

    server.payment = {'status': 'paid', 'can_pay': false, 'test': false};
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
    await tester.pumpAndSettle();
    expect(find.text('Paid. Thank you.'), findsOneWidget);
    expect(find.textContaining('Pay UGX'), findsNothing);
  });

  testWidgets('a host sees a paid booking but no way to pay', (tester) async {
    server.payment = {'status': 'unpaid', 'can_pay': false, 'test': false};
    await open(tester, account: 1);
    expect(find.textContaining('Pay UGX'), findsNothing);
    expect(find.text('Payment'), findsNothing);
  });

  testWidgets('servers without online payment show no payment section', (
    tester,
  ) async {
    server.payment = null;
    await open(tester);
    expect(find.text('Payment'), findsNothing);
    expect(find.text('Cancel Booking'), findsOneWidget);
  });
}
