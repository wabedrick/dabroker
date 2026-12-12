import 'dart:async';

import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/widgets/browse_listing_card.dart';
import 'package:broker_app/core/widgets/marketplace_search.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/lodgings/providers/lodging_list_provider.dart';
import 'package:broker_app/features/lodgings/screens/lodging_list_screen.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_card.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth() : super(AuthState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> stay(
  String id, {
  String total = '450000',
  bool photos = false,
}) => {
  'id': id,
  'title': 'Stay $id',
  'type': 'lodge',
  'city': 'Kampala',
  'price_per_night': 150000,
  'currency': 'UGX',
  'stay_quote': {'total': total, 'currency': 'UGX', 'nights': 3},
  if (photos)
    'media': [
      {'url': 'https://example.test/$id/first.png'},
      {'url': 'https://example.test/$id/second.png'},
    ],
};
Map<String, dynamic> page(
  List<Map<String, dynamic>> items, {
  int current = 1,
  int last = 1,
}) => {
  'data': items,
  'meta': {
    'current_page': current,
    'last_page': last,
    'per_page': 20,
    'total': 40,
  },
  'links': <String, dynamic>{},
};

void main() {
  late DioClient client;
  late ProviderContainer container;
  late List<RequestOptions> requests;
  late void Function(RequestOptions, RequestInterceptorHandler) respond;
  setUp(() {
    requests = [];
    respond = (request, handler) => handler.resolve(
      Response(requestOptions: request, data: page([stay('a')])),
    );
    client = DioClient(
      baseUrl: 'https://example.test/api/v1',
      tokenGetter: () async => null,
    );
    client.dio.interceptors.insert(
      0,
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          respond(request, handler);
        },
      ),
    );
    container = ProviderContainer(
      overrides: [
        dioClientProvider.overrideWithValue(client),
        authStateProvider.overrideWith((ref) => _Auth()),
      ],
    );
    addTearDown(container.dispose);
  });

  Future<void> open(WidgetTester tester, {bool show = true}) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: show ? const LodgingListScreen() : const SizedBox(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('refreshing quotes does not rebuild the search header', (
    tester,
  ) async {
    await open(tester);
    final header = tester.widget(find.byType(MarketplaceSearchBar));
    respond = (request, handler) => handler.resolve(
      Response(
        requestOptions: request,
        data: page([stay('a', total: '600000')]),
      ),
    );
    final refreshed = container.read(lodgingListProvider.notifier).refresh();
    await tester.pumpAndSettle();
    await refreshed;
    expect(
      identical(header, tester.widget(find.byType(MarketplaceSearchBar))),
      isTrue,
    );
    expect(
      container.read(lodgingListProvider).items.single.stayQuote?['total'],
      '600000',
    );
    expect(find.textContaining('600,000'), findsOneWidget);
  });

  testWidgets('returning to stays retains cards while availability refreshes', (
    tester,
  ) async {
    await open(tester);
    await open(tester, show: false);
    final pending = Completer<RequestInterceptorHandler>();
    respond = (request, handler) => pending.complete(handler);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: LodgingListScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(LodgingCard), findsOneWidget);
    for (var tick = 0; tick < 10 && !pending.isCompleted; tick++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(pending.isCompleted, isTrue);
    final handler = await pending.future;
    handler.resolve(
      Response(
        requestOptions: requests.last,
        data: page([stay('a', total: '510000')]),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      container.read(lodgingListProvider).items.single.stayQuote?['total'],
      '510000',
    );
  });

  testWidgets('failed next page retries that page and keeps the stay query', (
    tester,
  ) async {
    var fail = true;
    respond = (request, handler) {
      final number = request.queryParameters['page'] as int;
      if (number == 2 && fail) {
        handler.reject(
          DioException(
            requestOptions: request,
            type: DioExceptionType.connectionError,
          ),
        );
      } else {
        handler.resolve(
          Response(
            requestOptions: request,
            data: page(
              [stay(number == 1 ? 'a' : 'b')],
              current: number,
              last: 2,
            ),
          ),
        );
      }
    };
    await tester.runAsync(
      () => container
          .read(lodgingListProvider.notifier)
          .load(
            type: 'lodge',
            minPrice: 100000,
            checkIn: DateTime(2027, 1, 10),
            checkOut: DateTime(2027, 1, 13),
            guests: 3,
          ),
    );
    await open(tester);
    final more = container.read(lodgingListProvider.notifier).loadMore();
    await tester.pumpAndSettle();
    await more;
    expect(container.read(lodgingListProvider).items.single.id, 'a');
    fail = false;
    await tester.scrollUntilVisible(
      find.text('Retry loading stays').hitTestable(),
      200,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Retry loading stays'));
    await tester.pumpAndSettle();
    expect(requests.last.queryParameters, containsPair('page', 2));
    expect(
      requests.last.queryParameters,
      containsPair('check_in', '2027-01-10'),
    );
    expect(
      requests.last.queryParameters,
      containsPair('check_out', '2027-01-13'),
    );
    expect(requests.last.queryParameters, containsPair('guests', 3));
    expect(requests.last.queryParameters, containsPair('type', 'lodge'));
    expect(requests.last.queryParameters, containsPair('min_price', 100000.0));
    expect(container.read(lodgingListProvider).items.map((item) => item.id), [
      'a',
      'b',
    ]);
  });

  test('overlapping pages update quotes without duplicate stays', () async {
    respond = (request, handler) {
      final number = request.queryParameters['page'] as int;
      handler.resolve(
        Response(
          requestOptions: request,
          data: page(
            number == 1
                ? [stay('a'), stay('b')]
                : [stay('b', total: '600000'), stay('c'), stay('c')],
            current: number,
            last: 2,
          ),
        ),
      );
    };
    final notifier = container.read(lodgingListProvider.notifier);
    await notifier.load();
    await notifier.loadMore();
    final items = container.read(lodgingListProvider).items;
    expect(items.map((item) => item.id), ['a', 'b', 'c']);
    expect(items[1].stayQuote?['total'], '600000');
  });

  test(
    'a failed refresh retries page one with the selected stay dates',
    () async {
      final notifier = container.read(lodgingListProvider.notifier);
      await notifier.load(
        checkIn: DateTime(2027, 1, 10),
        checkOut: DateTime(2027, 1, 13),
        guests: 2,
      );
      respond = (request, handler) => handler.reject(
        DioException(
          requestOptions: request,
          type: DioExceptionType.connectionError,
        ),
      );
      await notifier.refresh();
      expect(container.read(lodgingListProvider).items.single.id, 'a');
      expect(container.read(lodgingListProvider).failedPage, 1);
      respond = (request, handler) => handler.resolve(
        Response(
          requestOptions: request,
          data: page([stay('a', total: '510000')]),
        ),
      );
      await notifier.retry();
      expect(requests.last.queryParameters, containsPair('page', 1));
      expect(
        requests.last.queryParameters,
        containsPair('check_in', '2027-01-10'),
      );
      expect(requests.last.queryParameters, containsPair('guests', 2));
      expect(container.read(lodgingListProvider).error, isNull);
      expect(container.read(lodgingListProvider).failedPage, isNull);
      expect(
        container.read(lodgingListProvider).items.single.stayQuote?['total'],
        '510000',
      );
    },
  );

  test('late pagination failure cannot replace a newer stay query', () async {
    final pending = Completer<RequestInterceptorHandler>();
    RequestOptions? oldRequest;
    respond = (request, handler) {
      if (request.queryParameters['page'] == 2) {
        oldRequest = request;
        pending.complete(handler);
      } else {
        handler.resolve(
          Response(
            requestOptions: request,
            data: page([
              stay(
                request.queryParameters['check_in'] == '2027-02-10'
                    ? 'new-query'
                    : 'old-query',
              ),
            ], last: 2),
          ),
        );
      }
    };
    final notifier = container.read(lodgingListProvider.notifier);
    await notifier.load(
      checkIn: DateTime(2027, 1, 10),
      checkOut: DateTime(2027, 1, 13),
    );
    final more = notifier.loadMore();
    final handler = await pending.future;
    await notifier.load(
      checkIn: DateTime(2027, 2, 10),
      checkOut: DateTime(2027, 2, 13),
    );
    handler.reject(
      DioException(
        requestOptions: oldRequest!,
        type: DioExceptionType.connectionError,
      ),
    );
    await more;
    final state = container.read(lodgingListProvider);
    expect(state.items.single.id, 'new-query');
    expect(state.error, isNull);
    expect(state.failedPage, isNull);
    expect(state.isLoading, isFalse);
  });

  test('repeated retry taps keep one request for the failed page', () async {
    final notifier = container.read(lodgingListProvider.notifier);
    respond = (request, handler) => handler.resolve(
      Response(requestOptions: request, data: page([stay('a')], last: 2)),
    );
    await notifier.load();
    respond = (request, handler) => handler.reject(
      DioException(
        requestOptions: request,
        type: DioExceptionType.connectionError,
      ),
    );
    await notifier.loadMore();
    final pending = Completer<RequestInterceptorHandler>();
    respond = (request, handler) => pending.complete(handler);
    final first = notifier.retry();
    final second = notifier.retry();
    final handler = await pending.future;
    expect(requests.length, 3);
    expect(requests.last.queryParameters['page'], 2);
    handler.resolve(
      Response(
        requestOptions: requests.last,
        data: page([stay('b')], current: 2, last: 2),
      ),
    );
    await Future.wait([first, second]);
    expect(container.read(lodgingListProvider).items.map((item) => item.id), [
      'a',
      'b',
    ]);
  });

  testWidgets('reordered stays retain their gallery page', (tester) async {
    tester.view.physicalSize = const Size(390, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var reversed = false;
    respond = (request, handler) => handler.resolve(
      Response(
        requestOptions: request,
        data: page(
          (reversed ? ['b', 'a'] : ['a', 'b'])
              .map((id) => stay(id, photos: true))
              .toList(),
        ),
      ),
    );
    await open(tester);
    final gallery = find.descendant(
      of: find.byKey(const ValueKey('a')),
      matching: find.byType(BrowseImageCarousel),
    );
    final original = tester.state(gallery);
    await tester.drag(
      find.descendant(of: gallery, matching: find.byType(PageView)),
      const Offset(-390, 0),
    );
    await tester.pumpAndSettle();
    reversed = true;
    final refreshed = container.read(lodgingListProvider.notifier).refresh();
    await tester.pumpAndSettle();
    await refreshed;
    await tester.scrollUntilVisible(
      gallery,
      250,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(identical(original, tester.state(gallery)), isTrue);
    expect(
      find.descendant(of: gallery, matching: find.text('2/2')),
      findsOneWidget,
    );
  });
}
