import 'dart:async';

import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/inquiries/screens/chat_screen.dart';
import 'package:broker_app/features/notifications/models/account_activity.dart';
import 'package:broker_app/features/notifications/models/notification_counters.dart';
import 'package:broker_app/features/notifications/models/notification_item.dart';
import 'package:broker_app/features/notifications/providers/activity_controller.dart';
import 'package:broker_app/features/notifications/providers/push_notifications_provider.dart';
import 'package:broker_app/features/notifications/repositories/activity_repository.dart';
import 'package:broker_app/features/notifications/repositories/dio_activity_repository.dart';
import 'package:broker_app/features/notifications/screens/notification_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/routed_app.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements DioClient {}

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth(List<String> roles)
    : super(
        AuthState(
          isAuthenticated: true,
          user: User(
            id: 1,
            name: 'Account',
            preferredRole: roles.first,
            roles: roles,
            status: 'active',
            createdAt: DateTime.utc(2026),
            updatedAt: DateTime.utc(2026),
          ),
        ),
      );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> entry(
  String id, {
  String type = 'auction.outbid',
  Object? target = const {'kind': 'auction', 'id': 'auction-1'},
  String? readAt,
}) => {
  'id': id,
  'type': type,
  'title': 'Title $id',
  'body': 'Body $id',
  'target': target,
  'read_at': readAt,
  'created_at': '2026-12-16T09:00:00Z',
};

AccountActivity activity(String id, {bool read = false}) => AccountActivity(
  id: id,
  type: 'booking.confirmed',
  title: id,
  body: '',
  createdAt: DateTime.utc(2026),
  readAt: read ? DateTime.utc(2026) : null,
);

class _FakeRepository implements ActivityRepository {
  final pages = <int, Completer<AccountActivityPage>>{};
  final reads = <String>[];
  Object? readError;
  Completer<void>? pendingAll;
  bool allRead = false;
  @override
  Future<AccountActivityPage> fetch({int page = 1}) =>
      (pages[page] = Completer()).future;
  @override
  Future<void> markRead(String id) async {
    reads.add(id);
    if (readError != null) throw readError!;
  }

  @override
  Future<void> markAllRead() async {
    if (pendingAll != null) await pendingAll!.future;
    if (readError != null) throw readError!;
    allRead = true;
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  group('repository', () {
    late Dio dio;
    late Object? Function(RequestOptions) reply;
    late List<RequestOptions> requests;
    setUp(() {
      dio = Dio();
      requests = [];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            requests.add(request);
            handler.resolve(
              Response(requestOptions: request, data: reply(request)),
            );
          },
        ),
      );
    });

    test('reads entries, targets, read state and paging', () async {
      reply = (_) => {
        'data': [
          entry('a'),
          entry('b', target: null, readAt: '2026-12-16T10:00:00Z'),
          entry('c', target: {'kind': '', 'id': 'x'}),
        ],
        'meta': {'current_page': 2, 'last_page': 3, 'total': 43},
      };
      final page = await DioActivityRepository(dio).fetch(page: 2);
      expect(requests.single.path, '/notifications');
      expect(requests.single.queryParameters, {'page': 2});
      expect((page.page, page.lastPage), (2, 3));
      expect(page.items.first.target, (kind: 'auction', id: 'auction-1'));
      expect(page.items.first.family, 'auction');
      expect(page.items[1].isRead, isTrue);
      expect(page.items[1].target, isNull);
      expect(page.items[2].target, isNull, reason: 'incomplete targets');
    });

    test('malformed pages fail with a readable message', () async {
      for (final body in <Object?>[
        ['not a map'],
        {'data': 'x'},
        {
          'data': [
            {...entry('a'), 'created_at': 'yesterday'},
          ],
        },
        {
          'data': [
            {...entry('a'), 'target': 'auction-1'},
          ],
        },
      ]) {
        reply = (_) => body;
        await expectLater(
          DioActivityRepository(dio).fetch(),
          throwsA(
            isA<ActivityFailure>().having(
              (f) => f.message,
              'message',
              contains('Could not read your notifications'),
            ),
          ),
        );
      }
    });

    test('read commands use the inbox endpoints', () async {
      reply = (_) => {'data': {}};
      await DioActivityRepository(dio).markRead('a/b');
      await DioActivityRepository(dio).markAllRead();
      expect(requests.map((r) => '${r.method} ${r.path}'), [
        'POST /notifications/a%2Fb/read',
        'POST /notifications/read-all',
      ]);
    });
  });

  group('controller', () {
    late _FakeRepository repository;
    late int readChanges;
    late ActivityController controller;
    setUp(() {
      repository = _FakeRepository();
      readChanges = 0;
      controller = ActivityController(
        repository,
        onReadChanged: () => readChanges++,
        now: () => DateTime.utc(2026, 12, 17),
      );
    });

    Future<void> loaded(List<AccountActivity> items, {int lastPage = 1}) async {
      unawaited(controller.load());
      repository.pages[1]!.complete(
        AccountActivityPage(items: items, page: 1, lastPage: lastPage),
      );
      await pumpEventQueue();
    }

    test(
      'booking events group across pages without merging different stays',
      () async {
        AccountActivity event(String id, String booking, String type) =>
            AccountActivity(
              id: id,
              type: type,
              title: 'Garden Lodge',
              body: '',
              createdAt: DateTime.utc(2026),
              target: (kind: 'booking', id: booking),
            );
        await loaded([
          event('request', 'one', 'booking.requested'),
          event('cancel', 'one', 'booking.cancelled_by_guest'),
          event('other', 'two', 'booking.cancelled_by_guest'),
        ], lastPage: 2);
        final more = controller.loadMore();
        repository.pages[2]!.complete(
          AccountActivityPage(
            items: [event('copy', 'one', 'booking.cancelled_by_guest')],
            page: 2,
            lastPage: 2,
          ),
        );
        await more;
        expect(controller.state.cards.map((c) => c.latest.id), [
          'cancel',
          'other',
        ]);
        await controller.markEntriesRead(
          controller.state.cards.first.unreadIds,
        );
        expect(
          repository.reads,
          unorderedEquals(['request', 'cancel', 'copy']),
        );
        expect(controller.state.cards.first.unreadIds, isEmpty);
        expect(controller.state.cards.last.unreadIds, ['other']);
        expect(readChanges, 1);
      },
    );

    test('later pages append without duplicates', () async {
      await loaded([activity('a'), activity('b')], lastPage: 2);
      expect(controller.state.hasMore, isTrue);
      unawaited(controller.loadMore());
      unawaited(controller.loadMore());
      repository.pages[2]!.complete(
        AccountActivityPage(
          items: [activity('b'), activity('c'), activity('c')],
          page: 2,
          lastPage: 2,
        ),
      );
      await pumpEventQueue();
      expect(controller.state.items.map((i) => i.id), ['a', 'b', 'c']);
      expect(controller.state.hasMore, isFalse);
    });

    test('a failed later page keeps loaded entries for a retry', () async {
      await loaded([activity('a')], lastPage: 2);
      unawaited(controller.loadMore());
      repository.pages[2]!.completeError(const ActivityFailure('Offline'));
      await pumpEventQueue();
      expect(controller.state.items, hasLength(1));
      expect(controller.state.moreError, 'Offline');
    });

    test(
      'reading shows at once, refreshes counters and undoes on failure',
      () async {
        await loaded([activity('a'), activity('b')]);
        await controller.markRead('a');
        expect(controller.state.items.first.isRead, isTrue);
        expect(readChanges, 1);
        await controller.markRead('a');
        expect(repository.reads, ['a'], reason: 'already read');
        repository.readError = const ActivityFailure('Offline');
        await controller.markRead('b');
        expect(controller.state.items.last.isRead, isFalse);
        expect(readChanges, 1);
      },
    );

    test('mark all read updates every entry or restores them', () async {
      await loaded([activity('a'), activity('b', read: true)]);
      repository.readError = const ActivityFailure('Offline');
      expect(await controller.markAllRead(), isFalse);
      expect(controller.state.hasUnread, isTrue);
      repository.readError = null;
      expect(await controller.markAllRead(), isTrue);
      expect(controller.state.hasUnread, isFalse);
      expect(repository.allRead, isTrue);
      expect(await controller.markAllRead(), isFalse, reason: 'nothing unread');
    });

    test('an older refresh cannot undo a successful read', () async {
      await loaded([activity('a')]);
      final refresh = controller.load();
      await controller.markRead('a');
      repository.pages[1]!.complete(
        AccountActivityPage(
          items: [activity('b'), activity('a')],
          page: 1,
          lastPage: 1,
        ),
      );
      await refresh;
      expect(controller.state.items.first.isRead, isFalse);
      expect(controller.state.items.last.isRead, isTrue);
    });

    test(
      'a failed bulk read preserves pages loaded during the request',
      () async {
        await loaded([activity('a')], lastPage: 2);
        repository.pendingAll = Completer();
        final read = controller.markAllRead();
        final more = controller.loadMore();
        repository.pages[2]!.complete(
          AccountActivityPage(items: [activity('b')], page: 2, lastPage: 2),
        );
        await more;
        repository.pendingAll!.completeError(const ActivityFailure('Offline'));
        expect(await read, isFalse);
        expect(controller.state.items.map((item) => item.id), ['a', 'b']);
        expect(controller.state.markingAll, isFalse);
      },
    );

    test(
      'a page fetched before a bulk read is fetched again on completion',
      () async {
        await loaded([activity('a')], lastPage: 2);
        final more = controller.loadMore();
        final stale = repository.pages[2]!;
        await controller.markAllRead();
        stale.complete(
          AccountActivityPage(items: [activity('b')], page: 2, lastPage: 2),
        );
        await pumpEventQueue();
        expect(repository.pages[2], isNot(same(stale)));
        repository.pages[2]!.complete(
          AccountActivityPage(
            items: [activity('b', read: true)],
            page: 2,
            lastPage: 2,
          ),
        );
        await more;
        expect(controller.state.hasUnread, isFalse);
      },
    );

    test('a disposed controller ignores late pages', () async {
      unawaited(controller.load());
      controller.dispose();
      repository.pages[1]!.complete(
        AccountActivityPage(items: [activity('a')], page: 1, lastPage: 1),
      );
      await pumpEventQueue();
    });
  });

  group('lists', () {
    test('received enquiries use the owner read marker', () {
      final json = {
        'public_id': 'chat-1',
        'message': 'Is it available?',
        'read_at': null,
        'buyer_read_at': '2026-12-16T09:00:00Z',
        'sender': {'name': 'Amina'},
        'property': {'title': 'Garden home'},
      };
      final received = NotificationItem.fromJson(
        json,
        NotificationCategory.receivedInquiries,
      );
      final sent = NotificationItem.fromJson(
        json,
        NotificationCategory.inquiries,
      );
      expect(received.isRead, isFalse);
      expect(received.title, 'Enquiry from Amina: Garden home');
      expect(sent.isRead, isTrue);
    });

    test('interested buyers read the API fields', () {
      final item = NotificationItem.fromJson({
        'id': 'fav-1',
        'favorited_at': '2026-12-15T09:00:00Z',
        'owner_read_at': null,
        'property': {'id': 'property-1', 'title': 'Garden home'},
        'buyer': {'id': 9, 'name': 'Amina'},
      }, NotificationCategory.interestedBuyers);
      expect(item.body, 'Amina saved Garden home');
      expect(item.relatedPropertyId, 'property-1');
      expect(item.createdAt, DateTime.utc(2026, 12, 15, 9));
      expect(item.isRead, isFalse);
    });

    test('the badge counts inbox entries instead of chats once available', () {
      NotificationCounters counters({int? inbox}) => NotificationCounters(
        unreadInquiries: 2,
        buyerUnreadInquiries: 1,
        unreadFavorites: 1,
        savedFavorites: 9,
        pendingReservations: 1,
        confirmedBookings: 0,
        unreadNotifications: inbox,
      );
      expect(counters(inbox: 4).badgeTotal, 6);
      expect(counters().badgeTotal, 5, reason: 'older servers');
    });
  });

  group('screen', () {
    late List<String> paths;
    Future<void> open(
      WidgetTester tester,
      List<String> roles, {
      bool unreadOnNextPage = false,
      bool failRefresh = false,
      bool failReservationsOnce = false,
      bool bookingActivity = false,
      bool repeatedCancellation = false,
    }) async {
      paths = [];
      final client = _Client();
      final dio = Dio();
      when(() => client.dio).thenReturn(dio);
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            paths.add(request.path);
            if (request.path == '/host/bookings') {
              expect(request.queryParameters['view'], 'notifications');
              if (failReservationsOnce &&
                  paths.where((p) => p == request.path).length == 1) {
                handler.reject(
                  DioException.badResponse(
                    statusCode: 500,
                    requestOptions: request,
                    response: Response(
                      requestOptions: request,
                      statusCode: 500,
                      data: {'message': 'private server diagnostics'},
                    ),
                  ),
                );
                return;
              }
            }
            if (failRefresh &&
                request.path == '/notifications' &&
                paths.where((path) => path == '/notifications').length == 2) {
              handler.resolve(
                Response(requestOptions: request, data: {'data': 'invalid'}),
              );
              return;
            }
            final data = switch (request.path) {
              '/bookings/stay-42' => {
                'data': {
                  'id': 42,
                  'public_id': 'stay-42',
                  'user_id': 2,
                  'lodging_id': 15,
                  'guests_count': 2,
                  'rooms_count': 1,
                  'total_price': '95000.00',
                  'price_currency': 'UGX',
                  'check_in': '2026-12-29',
                  'check_out': '2026-12-30',
                  'status': 'pending',
                  'lodging': {
                    'id': 'lodge-15',
                    'host_id': 1,
                    'title': 'Garden Lodge',
                  },
                  'user': {
                    'id': 2,
                    'name': 'Amina',
                    'preferred_role': null,
                    'status': 'active',
                    'created_at': '2026-12-16T09:00:00Z',
                    'updated_at': '2026-12-16T09:00:00Z',
                  },
                },
              },
              '/bookings' => {
                'data': [
                  if (paths.where((p) => p == '/bookings').length > 1)
                    {
                      'id': 50,
                      'public_id': 'stay-50',
                      'lodging': {'title': 'Lake House'},
                      'status': 'confirmed',
                      'check_in': '2027-01-03',
                      'check_out': '2027-01-04',
                    },
                ],
              },
              '/host/bookings' => {
                'data': [
                  {
                    'id': 42,
                    'public_id': 'stay-42',
                    'user': {'name': 'Amina'},
                    'lodging': {'title': 'Garden Lodge'},
                    'check_in': '2026-12-29',
                    'check_out': '2026-12-30',
                    'created_at': '2026-12-23T12:00:00Z',
                    'status': 'pending',
                  },
                ],
              },
              '/notifications' => {
                'data': [
                  if (repeatedCancellation)
                    for (final id in ['cancel-1', 'cancel-2', 'cancel-3'])
                      {
                        ...entry(
                          id,
                          type: 'booking.cancelled_by_host',
                          target: {'kind': 'booking', 'id': 'stay-42'},
                        ),
                        'title': 'Booking cancelled',
                        'body':
                            'The host cancelled your booking at Garden Lodge.',
                      }
                  else
                    entry(
                      'n1',
                      readAt: unreadOnNextPage ? '2026-12-16T10:00:00Z' : null,
                      type: bookingActivity
                          ? 'booking.requested'
                          : 'inquiry.reply',
                      target: bookingActivity
                          ? {'kind': 'booking', 'id': 'stay-42'}
                          : {'kind': 'inquiry', 'id': 'chat-1'},
                    ),
                ],
                'meta': {
                  'current_page': 1,
                  'last_page': unreadOnNextPage ? 2 : 1,
                },
              },
              '/notifications/counters' => {
                'data': {
                  'unread_notifications':
                      paths.contains('/notifications/read-all') ? 0 : 1,
                },
              },
              _ => {'data': []},
            };
            handler.resolve(Response(requestOptions: request, data: data));
          },
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            startRouterAt(const NotificationScreen()),
            dioClientProvider.overrideWithValue(client),
            authStateProvider.overrideWith((ref) => _Auth(roles)),
          ],
          child: const RoutedTestApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    List<String> tabs(WidgetTester tester) => tester
        .widgetList<Tab>(find.byType(Tab))
        .map((tab) => tab.text!)
        .toList();

    testWidgets('buyers see activity, chats, bookings and favourites', (
      tester,
    ) async {
      await open(tester, ['buyer']);
      expect(tabs(tester), ['Activity', 'My chats', 'Bookings', 'Favourites']);
      expect(find.text('Title n1'), findsOneWidget);
    });

    testWidgets('hosts can switch from empty guest bookings to reservations', (
      tester,
    ) async {
      await open(tester, ['host']);
      await tester.tap(find.text('Bookings'));
      await tester.pumpAndSettle();
      expect(find.text('No stays booked as a guest yet'), findsOneWidget);
      expect(paths, isNot(contains('/host/bookings')));
      await tester.tap(find.text('View reservations'));
      await tester.pumpAndSettle();
      expect(find.text('Garden Lodge'), findsOneWidget);
      expect(paths, contains('/host/bookings'));
    });

    testWidgets('guests see new stays on returning to empty bookings', (
      tester,
    ) async {
      await open(tester, ['buyer']);
      await tester.tap(find.text('Bookings'));
      await tester.pumpAndSettle();
      expect(find.text('No stays booked as a guest yet'), findsOneWidget);
      expect(find.text('View reservations'), findsNothing);
      await tester.tap(find.text('Activity'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bookings'));
      await tester.pumpAndSettle();
      expect(find.text('Lake House'), findsOneWidget);
      expect(paths, isNot(contains('/host/bookings')));
    });

    testWidgets('owners who host also get enquiries, reservations and buyers', (
      tester,
    ) async {
      await open(tester, ['seller', 'host']);
      expect(tabs(tester), [
        'Activity',
        'Enquiries',
        'Reservations',
        'My chats',
        'Bookings',
        'Interested buyers',
      ]);
      await tester.tap(find.text('Enquiries'));
      await tester.pumpAndSettle();
      expect(paths, contains('/owner/inquiries'));
    });

    testWidgets(
      'host retries a server failure and opens a reservation by public ID',
      (tester) async {
        await open(tester, ['host'], failReservationsOnce: true);
        await tester.tap(find.text('Reservations'));
        await tester.pumpAndSettle();
        expect(find.textContaining('HTTP 500'), findsOneWidget);
        expect(find.textContaining('private server diagnostics'), findsNothing);
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Amina ·'), findsOneWidget);
        expect(find.text('Ref #STAY-42'), findsOneWidget);
        expect(find.text('Approve'), findsOneWidget);
        expect(find.text('Reject'), findsOneWidget);
        await tester.tap(find.textContaining('Garden Lodge'));
        await tester.pumpAndSettle();
        expect(find.text('Booking Details'), findsOneWidget);
        expect(find.text('Garden Lodge'), findsOneWidget);
        expect(
          paths.where((path) => path == '/bookings/stay-42'),
          hasLength(1),
        );
      },
    );

    testWidgets(
      'a booking activity opens details for a guest with no preferred role',
      (tester) async {
        await open(tester, ['host'], bookingActivity: true);
        await tester.tap(find.text('Title n1'));
        await tester.pumpAndSettle();
        expect(find.text('Booking Details'), findsOneWidget);
        expect(find.text('Garden Lodge'), findsOneWidget);
        expect(
          paths.where((path) => path == '/bookings/stay-42'),
          hasLength(1),
        );
      },
    );

    testWidgets(
      'three cancellation notices show once and open the right booking',
      (tester) async {
        await open(tester, ['host'], repeatedCancellation: true);
        expect(
          find.textContaining(RegExp('cancelled', caseSensitive: false)),
          findsOneWidget,
        );
        expect(find.text('Ref #STAY-42'), findsOneWidget);
        await tester.tap(find.text('Booking cancelled'));
        await tester.pumpAndSettle();
        expect(find.text('Booking Details'), findsOneWidget);
        for (final id in ['cancel-1', 'cancel-2', 'cancel-3']) {
          expect(paths, contains('/notifications/$id/read'));
        }
      },
    );

    testWidgets('push refresh updates both the open inbox and badge', (
      tester,
    ) async {
      await open(tester, ['buyer']);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(NotificationScreen)),
        listen: false,
      );
      paths.clear();
      final refresh = container.read(notificationServiceProvider).onRefresh();
      await tester.pumpAndSettle();
      await refresh;
      expect(
        paths,
        unorderedEquals(['/notifications', '/notifications/counters']),
      );
    });

    testWidgets('mark all reaches unread activity on later pages', (
      tester,
    ) async {
      await open(tester, ['buyer'], unreadOnNextPage: true);
      await tester.tap(find.byTooltip('Mark all as read'));
      await tester.pumpAndSettle();
      expect(paths, contains('/notifications/read-all'));
      expect(find.byTooltip('Mark all as read'), findsNothing);
    });

    testWidgets('refresh failure keeps activity visible and allows retry', (
      tester,
    ) async {
      await open(tester, ['buyer'], failRefresh: true);
      await tester.tap(find.byTooltip('Refresh'));
      await tester.pumpAndSettle();
      expect(find.text('Title n1'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsNothing);
      expect(paths.where((path) => path == '/notifications'), hasLength(3));
    });

    testWidgets('tapping an entry marks it read and opens its target', (
      tester,
    ) async {
      await open(tester, ['buyer']);
      expect(find.byTooltip('Mark all as read'), findsOneWidget);
      await tester.tap(find.text('Title n1'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(paths, contains('/notifications/n1/read'));
      expect(find.byType(ChatScreen), findsOneWidget);
    });
  });
}
