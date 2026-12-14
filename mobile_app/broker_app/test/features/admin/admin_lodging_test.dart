import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/lodging_list_response.dart';
import 'package:broker_app/data/models/pagination.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/admin/data/admin_repository.dart';
import 'package:broker_app/features/admin/providers/admin_lodging_provider.dart';
import 'package:broker_app/features/admin/screens/admin_lodging_list_screen.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class Client implements DioClient {
  @override
  final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid'));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

User account(int id, {bool staff = true}) => User(
  id: id,
  name: 'Reviewer $id',
  status: 'active',
  preferredRole: staff ? 'admin' : 'host',
  roles: [staff ? 'admin' : 'host'],
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

class Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  Auth() : super(AuthState(user: account(1), isAuthenticated: true));
  void change(int id, {bool staff = true}) =>
      state = AuthState(user: account(id, staff: staff), isAuthenticated: true);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class Repository extends Fake implements AdminRepository {
  final pages = <Completer<LodgingListResponse>>[];
  Completer<Lodging>? decision;
  int posts = 0;
  @override
  Future<LodgingListResponse> fetchLodgings({int page = 1, String? status}) {
    final result = Completer<LodgingListResponse>();
    pages.add(result);
    return result.future;
  }

  @override
  Future<Lodging> approveLodging(String id) {
    posts++;
    return decision!.future;
  }
}

class CachedAdapter implements HttpClientAdapter {
  int gets = 0;
  bool approved = false;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.method == 'GET') gets++;
    if (options.method == 'POST') approved = true;
    final row = {
      'id': 'stay',
      'title': 'Garden lodge',
      'status': approved ? 'approved' : 'pending',
    };
    final data = options.method == 'POST'
        ? {'data': row}
        : {
            'data': approved ? [] : [row],
            'meta': {
              'current_page': 1,
              'last_page': 1,
              'per_page': 20,
              'total': approved ? 0 : 1,
            },
          };
    return ResponseBody.fromString(
      jsonEncode(data),
      200,
      headers: {
        'content-type': ['application/json'],
        'cache-control': ['public, max-age=300'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

LodgingListResponse page(int page, List<String> ids) => LodgingListResponse(
  data: ids.map((id) => Lodging(id: id, title: id)).toList(),
  meta: PaginationMeta(currentPage: page, lastPage: 3, perPage: 2, total: 6),
);

void main() {
  test('a cached pending response cannot hide a successful approval', () async {
    final adapter = CachedAdapter();
    final client = DioClient(
      baseUrl: 'https://example.invalid',
      tokenGetter: () async => null,
      httpClientAdapter: adapter,
    );
    final query = {'page': 1, 'status': 'pending'};
    await client.dio.get('/admin/lodgings', queryParameters: query);
    await client.dio.get('/admin/lodgings', queryParameters: query);
    expect(adapter.gets, 1); // Proves the underlying stale entry exists.
    final repository = AdminRepository(client);
    await repository.approveLodging('stay');
    expect((await repository.fetchLodgings(status: 'pending')).data, isEmpty);
    expect(adapter.gets, 2);
    client.dio.close(force: true);
  });
  test('non-staff notifiers cannot fetch or submit decisions', () async {
    final repo = Repository();
    final feed = AdminLodgingsNotifier(repo, 'pending', allowed: false);
    await feed.load();
    expect(repo.pages, isEmpty);
    final action = AdminLodgingAction(repo, 'stay', allowed: false);
    expect(await action.decide(), isFalse);
    expect(repo.posts, 0);
    feed.dispose();
    action.dispose();
  });
  test(
    'feed ignores stale pages and retires pagination after a failed refresh',
    () async {
      final repo = Repository();
      final notifier = AdminLodgingsNotifier(repo, 'pending');
      repo.pages[0].complete(page(1, ['a', 'b']));
      await Future<void>.delayed(Duration.zero);
      final more = notifier.load(more: true);
      final refresh = notifier.load();
      repo.pages[2].completeError('offline');
      await refresh;
      repo.pages[1].complete(page(2, ['c']));
      await more;
      expect(notifier.state.items.map((e) => e.id), ['a', 'b']);
      expect(notifier.state.page, 0);
      expect(notifier.state.hasMore, isFalse);
      notifier.dispose();
    },
  );
  test(
    'decision is single flight and disposed sessions cannot report success',
    () async {
      final repo = Repository()..decision = Completer<Lodging>();
      var changed = false;
      final notifier = AdminLodgingAction(
        repo,
        'stay',
        allowed: true,
        onChanged: () => changed = true,
      );
      final first = notifier.decide();
      expect(await notifier.decide(), isFalse);
      notifier.dispose();
      repo.decision!.complete(
        const Lodging(id: 'stay', title: 'Stay', status: 'approved'),
      );
      expect(await first, isFalse);
      expect(changed, isFalse);
      expect(repo.posts, 1);
    },
  );

  late Client client;
  late Auth auth;
  late List<RequestOptions> requests;
  var status = 'pending',
      failApproval = false,
      failReads = false,
      unwrapped = false;
  Completer<void>? hold;
  Map<String, dynamic> row([String id = 'stay']) => {
    'id': id,
    'title': 'Garden lodge with a peaceful private courtyard',
    'type': 'lodge',
    'status': status,
    'price_per_night': '150000',
    'currency': 'UGX',
    'city': 'Kampala',
    'country': 'Uganda',
    'total_rooms': 5,
    'max_guests': 3,
    'host_id': 7,
    'host': {'id': 7, 'name': 'Garden host'},
  };
  setUp(() {
    client = Client();
    auth = Auth();
    requests = [];
    status = 'pending';
    failApproval = false;
    failReads = false;
    unwrapped = false;
    hold = null;
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, handler) async {
          requests.add(r);
          if (failReads && r.method == 'GET') {
            handler.reject(
              DioException(
                requestOptions: r,
                type: DioExceptionType.connectionError,
              ),
            );
            return;
          }
          if (r.path.endsWith('/approve') && failApproval) {
            handler.reject(
              DioException(
                requestOptions: r,
                type: DioExceptionType.badResponse,
                response: Response(
                  requestOptions: r,
                  statusCode: 422,
                  data: {
                    'errors': {
                      'verification': [
                        'Approve the host identity and ownership evidence.',
                      ],
                    },
                  },
                ),
              ),
            );
            return;
          }
          dynamic data;
          if (r.path.endsWith('/approve') || r.path.endsWith('/reject')) {
            if (hold != null) await hold!.future;
            status = r.path.endsWith('/approve') ? 'approved' : 'rejected';
            data = unwrapped ? row() : {'data': row()};
          } else if (r.path == '/admin/marketplace/verifications') {
            data = {
              'data': [],
              'lodging_review': {
                'host': {
                  'id': 7,
                  'name': 'Garden host',
                  'email': 'host@example.invalid',
                  'email_verified_at': '2026-01-01',
                },
                'lodging': {'title': row()['title']},
                'publication_ready': false,
                'requirements': [
                  'Approve the host identity and ownership evidence.',
                ],
              },
            };
          } else if (r.path == '/admin/lodgings') {
            final requestedPage = r.queryParameters['page'] as int;
            data = {
              'data': r.queryParameters['status'] == status
                  ? [row(requestedPage == 1 ? 'stay' : 'second-stay')]
                  : [],
              'meta': {
                'current_page': requestedPage,
                'last_page': 2,
                'per_page': 1,
                'total': 2,
              },
            };
          } else {
            data = {};
          }
          handler.resolve(
            Response(requestOptions: r, statusCode: 200, data: data),
          );
        },
      ),
    );
  });
  Future<void> open(
    WidgetTester tester, {
    Brightness brightness = Brightness.light,
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioClientProvider.overrideWithValue(client),
          authStateProvider.overrideWith((ref) => auth),
        ],
        child: MaterialApp(
          theme: ThemeData(brightness: brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const AdminLodgingListScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder vertical() => find
      .byWidgetPredicate(
        (w) =>
            w is Scrollable &&
            axisDirectionToAxis(w.axisDirection) == Axis.vertical,
      )
      .first;
  Future<void> reveal(WidgetTester tester, String text) async {
    await tester.scrollUntilVisible(
      find.text(text),
      240,
      scrollable: vertical(),
    );
    await tester.pumpAndSettle();
  }

  for (final theme in Brightness.values) {
    testWidgets('lodging cards and decisions fit $theme with enlarged text', (
      tester,
    ) async {
      await open(tester, brightness: theme, scale: 2);
      await reveal(tester, 'Approve');
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Approve').first);
      await tester.pumpAndSettle();
      expect(find.text('Approve lodging?'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Confirm approval'));
      await tester.pumpAndSettle();
      expect(requests.where((r) => r.path.endsWith('/approve')).length, 1);
      expect(find.text("Lodging approved."), findsOneWidget);
      await tester.tap(find.text('Approved').first);
      await tester.pumpAndSettle();
      expect(find.text(row()['title'] as String), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'verification failures stay visible and open only this lodging review',
    (tester) async {
      failApproval = true;
      await open(tester);
      await reveal(tester, 'Approve');
      await tester.tap(find.text('Approve').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm approval'));
      await tester.pumpAndSettle();
      expect(find.text('Verification needed before approval'), findsOneWidget);
      await reveal(tester, 'Review host & evidence');
      await tester.tap(find.text('Review host & evidence').first);
      await tester.pumpAndSettle();
      final request = requests.lastWhere(
        (r) => r.path == '/admin/marketplace/verifications',
      );
      expect(request.queryParameters['lodging'], 'stay');
      expect(request.queryParameters.containsKey('status'), isFalse);
      expect(find.text('Host: Garden host'), findsOneWidget);
      expect(find.text('host@example.invalid'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'rejection validates a reason and submits the trimmed explanation',
    (tester) async {
      await open(tester);
      await reveal(tester, 'Reject');
      await tester.tap(find.text('Reject').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm rejection'));
      await tester.pumpAndSettle();
      expect(find.text('Please explain what needs to change.'), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField),
        '  Add clear room photos  ',
      );
      await tester.tap(find.text('Confirm rejection'));
      await tester.pumpAndSettle();
      expect(
        requests.singleWhere((r) => r.path.endsWith('/reject')).data['reason'],
        'Add clear room photos',
      );
      expect(find.text("Lodging rejected."), findsOneWidget);
    },
  );
  testWidgets(
    'changing accounts with a confirmation open prevents the decision',
    (tester) async {
      await open(tester);
      await reveal(tester, 'Approve');
      await tester.tap(find.text('Approve').first);
      await tester.pumpAndSettle();
      auth.change(2, staff: false);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Confirm approval'),
            )
            .onPressed,
        isNull,
      );
      expect(requests.where((r) => r.path.endsWith('/approve')), isEmpty);
    },
  );
  testWidgets(
    'load more exposes later lodgings without discarding the first page',
    (tester) async {
      await open(tester);
      await reveal(tester, 'Load more lodgings');
      await tester.tap(find.text('Load more lodgings'));
      await tester.pumpAndSettle();
      expect(
        requests.any(
          (r) => r.path == '/admin/lodgings' && r.queryParameters['page'] == 2,
        ),
        isTrue,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AdminLodgingListScreen)),
      );
      expect(
        container.read(adminLodgingsProvider('pending')).items.map((e) => e.id),
        ['stay', 'second-stay'],
      );
    },
  );
  test(
    'unwrapped success receipts are accepted and invalid receipts fail safely',
    () async {
      unwrapped = true;
      final repo = AdminRepository(client);
      expect((await repo.approveLodging('stay')).status, 'approved');
      await expectLater(
        repo.approveLodging('different-id'),
        throwsFormatException,
      );
    },
  );
}
