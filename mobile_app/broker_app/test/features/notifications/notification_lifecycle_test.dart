import 'dart:async';

import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/notifications/models/notification_counters.dart';
import 'package:broker_app/features/notifications/models/notification_item.dart';
import 'package:broker_app/features/notifications/providers/notification_counters_provider.dart';
import 'package:broker_app/features/notifications/providers/notification_list_provider.dart';
import 'package:broker_app/features/notifications/repositories/notification_repository.dart';
import 'package:broker_app/features/notifications/services/notification_background_handler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements NotificationRepository {}

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth() : super(AuthState());
  void signIn(int id) => state = AuthState(
    isAuthenticated: true,
    user: User(
      id: id,
      name: 'Account',
      preferredRole: 'buyer',
      status: 'active',
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    ),
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

NotificationCounters counters(int count) => NotificationCounters(
  unreadInquiries: count,
  buyerUnreadInquiries: 0,
  unreadFavorites: 0,
  savedFavorites: 0,
  pendingReservations: 0,
  confirmedBookings: 0,
);
NotificationItem item(String id) => NotificationItem(
  id: id,
  title: id,
  body: '',
  createdAt: DateTime.utc(2026),
  isRead: false,
  category: NotificationCategory.inquiries,
);

void main() {
  late _Repository repository;
  setUp(() {
    repository = _Repository();
  });

  test(
    'a saved read refreshes counters after an older request finishes',
    () async {
      final response = Completer<NotificationCounters>();
      when(repository.fetchCounters).thenAnswer((_) => response.future);
      final notifier = NotificationCountersNotifier(repository);
      addTearDown(notifier.dispose);
      final first = notifier.fetchCounters();
      final afterRead = notifier.refreshAfterRead();
      when(repository.fetchCounters).thenAnswer((_) async => counters(0));
      response.complete(counters(1));
      await Future.wait([first, afterRead]);
      expect(notifier.state.counters?.unreadInquiries, 0);
      verify(repository.fetchCounters).called(2);
    },
  );

  test('overlapping counter refreshes wait for the same request', () async {
    final response = Completer<NotificationCounters>();
    when(repository.fetchCounters).thenAnswer((_) => response.future);
    final notifier = NotificationCountersNotifier(repository);
    addTearDown(notifier.dispose);
    final first = notifier.fetchCounters();
    final second = notifier.refresh();
    expect(identical(first, second), isTrue);
    var done = false;
    second.then((_) => done = true);
    await Future<void>.delayed(Duration.zero);
    expect(done, isFalse);
    response.complete(counters(4));
    await second;
    expect(notifier.state.counters?.unreadInquiries, 4);
    verify(repository.fetchCounters).called(1);
  });
  test(
    'counter success and failure after disposal cannot write state',
    () async {
      for (final fail in [false, true]) {
        final response = Completer<NotificationCounters>();
        when(repository.fetchCounters).thenAnswer((_) => response.future);
        final notifier = NotificationCountersNotifier(repository);
        final pending = notifier.fetchCounters();
        notifier.dispose();
        if (fail) {
          response.completeError(StateError('Offline'));
        } else {
          response.complete(counters(1));
        }
        await pending;
      }
    },
  );
  test(
    'an older forced notification load cannot replace newer results',
    () async {
      final responses = [
        Completer<List<NotificationItem>>(),
        Completer<List<NotificationItem>>(),
      ];
      var request = 0;
      when(
        () => repository.fetchNotifications(NotificationCategory.inquiries),
      ).thenAnswer((_) => responses[request++].future);
      final notifier = NotificationListNotifier(repository);
      addTearDown(notifier.dispose);
      final old = notifier.load(NotificationCategory.inquiries);
      final current = notifier.load(
        NotificationCategory.inquiries,
        force: true,
      );
      responses.last.complete([item('new')]);
      await current;
      responses.first.complete([item('old')]);
      await old;
      expect(
        notifier.state[NotificationCategory.inquiries]?.requireValue.single.id,
        'new',
      );
    },
  );
  test(
    'background scope lives until its repository request actually finishes',
    () async {
      final response = Completer<NotificationCounters>();
      when(repository.fetchCounters).thenAnswer((_) => response.future);
      var disposed = false;
      final container = ProviderContainer(
        overrides: [
          notificationRepositoryProvider.overrideWith((ref) {
            ref.onDispose(() => disposed = true);
            return repository;
          }),
        ],
      );
      final pending = refreshNotificationCountersInContainer(container);
      expect(disposed, isFalse);
      response.complete(counters(1));
      await pending;
      expect(disposed, isTrue);
      verify(repository.fetchCounters).called(1);
    },
  );
  test('a failed background request still disposes the scope', () async {
    when(
      repository.fetchCounters,
    ).thenAnswer((_) async => throw StateError('Offline'));
    var disposed = false;
    final container = ProviderContainer(
      overrides: [
        notificationRepositoryProvider.overrideWith((ref) {
          ref.onDispose(() => disposed = true);
          return repository;
        }),
      ],
    );
    await expectLater(
      refreshNotificationCountersInContainer(container),
      throwsStateError,
    );
    expect(disposed, isTrue);
  });
  test(
    'switching accounts clears counters and discards the previous request',
    () async {
      final responses = <Completer<NotificationCounters>>[];
      when(repository.fetchCounters).thenAnswer((_) {
        final response = Completer<NotificationCounters>();
        responses.add(response);
        return response.future;
      });
      final auth = _Auth()..signIn(1);
      final container = ProviderContainer(
        overrides: [
          authStateProvider.overrideWith((_) => auth),
          notificationRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final old = container
          .read(notificationCountersProvider.notifier)
          .refresh();
      auth.signIn(2);
      expect(container.read(notificationCountersProvider).counters, isNull);
      final current = container
          .read(notificationCountersProvider.notifier)
          .refresh();
      responses.first.complete(counters(99));
      await old;
      responses.last.complete(counters(2));
      await current;
      expect(
        container.read(notificationCountersProvider).counters?.unreadInquiries,
        2,
      );
    },
  );
}
