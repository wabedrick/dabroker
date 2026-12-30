import 'package:broker_app/app/routes.dart';
import 'package:go_router/go_router.dart';
import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_features_provider.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/marketplace/screens/property_boost_screen.dart';
import 'package:broker_app/features/properties/screens/owner_property_list_screen.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/routed_app.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements DioClient {}

class _OwnerAuth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _OwnerAuth()
    : super(
        AuthState(
          user: User(
            id: 1,
            name: 'Demo owner',
            preferredRole: 'owner',
            roles: const ['owner'],
            status: 'active',
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
          isAuthenticated: true,
        ),
      );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<List<RequestOptions>> _open(
  WidgetTester tester, {
  bool eligible = true,
  bool ownerMenu = false,
  bool watchSearch = false,
  Widget? start,
  AppFeatures? features = const AppFeatures(digitalPurchases: true),
  Brightness brightness = Brightness.light,
  double scale = 1,
}) async {
  final client = _Client();
  final dio = Dio();
  final requests = <RequestOptions>[];
  var reserved = false;
  when(() => client.dio).thenReturn(dio);
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (request, handler) {
        requests.add(request);
        dynamic data;
        if (request.method == 'POST') {
          reserved = true;
          data = {'data': {}};
        } else if (request.path == '/properties') {
          data = {
            'data': [
              {
                'id': 'property-id',
                'title': 'Owner apartment',
                'metadata': {'promotion_label': reserved ? 'Sponsored' : null},
              },
            ],
            'meta': {
              'current_page': 1,
              'last_page': 1,
              'per_page': 15,
              'total': 1,
            },
            'links': {'first': '', 'last': ''},
          };
        } else if (request.path == '/owner/properties') {
          data = {
            'data': [
              if (request.queryParameters['status'] == null ||
                  request.queryParameters['status'] == 'approved')
                {
                  'id': 'property-id',
                  'title': 'Owner apartment',
                  'status': 'approved',
                  'is_available': true,
                  'category': 'rent',
                  'identity_checks': {'identity_verified': true},
                },
            ],
            'meta': {
              'current_page': 1,
              'last_page': 1,
              'per_page': 20,
              'total': 1,
            },
            'links': {'first': '', 'last': ''},
          };
        } else if (request.path.endsWith('promotion-catalog')) {
          data = {
            'data': {
              'property': {'title': 'Owner apartment'},
              'included_boost': {
                'can_reserve': eligible,
                'remaining': eligible ? 2 : 0,
                'allowance': eligible ? 2 : 0,
                'duration_days': 1,
                'resets_at': DateTime.now()
                    .toUtc()
                    .add(const Duration(days: 10))
                    .toIso8601String(),
                'plan_name': 'Owner Plus',
                if (!eligible)
                  'unavailable_reason':
                      'Choose an active owner subscription to use included boosts.',
              },
            },
          };
        } else {
          final page = request.queryParameters['page'] ?? 1;
          data = {
            'data': [
              {
                'public_id': 'campaign-$page',
                'state': page == 1 ? 'active' : 'expired',
                'starts_at': '2026-12-12T09:00:00Z',
                'ends_at': '2026-12-13T09:00:00Z',
                'impressions': '12',
                'views': '3',
                'enquiries': '1',
              },
            ],
            'last_page': 2,
          };
        }
        handler.resolve(Response(requestOptions: request, data: data));
      },
    ),
  );
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        startRouterAt(
          Consumer(
            builder: (context, ref, _) {
              if (watchSearch) ref.watch(propertyListProvider);
              if (start != null) return start;
              return ownerMenu
                  ? const OwnerPropertyListScreen()
                  : const PropertyBoostScreen(propertyId: 'property-id');
            },
          ),
        ),
        dioClientProvider.overrideWithValue(client),
        authStateProvider.overrideWith((_) => _OwnerAuth()),
        appFeaturesProvider.overrideWith(
          (ref) => features ?? (throw Exception('offline')),
        ),
      ],
      child: RoutedTestApp(
        theme: ThemeData(brightness: brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return requests;
}

void main() {
  testWidgets('cancelling the time picker preserves an immediate reservation', (
    tester,
  ) async {
    final requests = await _open(tester);
    await tester.scrollUntilVisible(
      find.text('Start now · choose a later time').hitTestable(),
      160,
    );
    await tester.tap(find.text('Start now · choose a later time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.byType(TimePickerDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(requests.where((request) => request.method == 'POST'), isEmpty);
    await tester.scrollUntilVisible(
      find.text('Use included boost').hitTestable(),
      160,
    );
    await tester.tap(find.text('Use included boost'));
    await tester.pumpAndSettle();
    final reservation = requests.singleWhere(
      (request) => request.method == 'POST',
    );
    expect((reservation.data as Map).containsKey('starts_at'), isFalse);
    expect(find.text('Boost reserved'), findsOneWidget);
  });
  for (final brightness in Brightness.values) {
    testWidgets(
      'promotion eligibility and history fit $brightness with larger text',
      (tester) async {
        final requests = await _open(
          tester,
          eligible: false,
          brightness: brightness,
          scale: 2,
        );
        await tester.scrollUntilVisible(find.text('Use included boost'), 180);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Use included boost'),
              )
              .onPressed,
          isNull,
        );
        expect(requests.where((request) => request.method == 'POST'), isEmpty);
        await tester.scrollUntilVisible(
          find.text('Load more promotions').hitTestable(),
          180,
        );
        await tester.tap(find.text('Load more promotions'));
        await tester.pumpAndSettle();
        expect(requests.last.queryParameters['page'], 2);
        await tester.scrollUntilVisible(
          find.text('expired').hitTestable(),
          180,
        );
        expect(find.text('expired'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('reserving a boost refreshes an already cached property search', (
    tester,
  ) async {
    await _open(tester, watchSearch: true);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(PropertyBoostScreen)),
    );
    final initialized = container
        .read(propertyListProvider.notifier)
        .initialize();
    await tester.pumpAndSettle();
    await initialized;
    expect(
      container
          .read(propertyListProvider)
          .items
          .single
          .metadata?['promotion_label'],
      isNull,
    );
    await tester.scrollUntilVisible(
      find.text('Use included boost').hitTestable(),
      160,
    );
    await tester.tap(find.text('Use included boost'));
    await tester.pumpAndSettle();
    expect(
      container
          .read(propertyListProvider)
          .items
          .single
          .metadata?['promotion_label'],
      'Sponsored',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelling the schedule picker never reserves a boost', (
    tester,
  ) async {
    final requests = await _open(tester);
    await tester.scrollUntilVisible(
      find.text('Start now · choose a later time').hitTestable(),
      160,
    );
    await tester.tap(find.text('Start now · choose a later time'));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(requests.where((request) => request.method == 'POST'), isEmpty);
    expect(tester.takeException(), isNull);
  });

  for (final features in [const AppFeatures(), null]) {
    testWidgets('saved links open no plan or promotion page when the server says '
        '${features == null ? 'nothing' : 'they are off'}', (tester) async {
      for (final path in [
        AppRoutes.catalog(),
        AppRoutes.propertyBoost('property-id'),
        AppRoutes.propertyPromotions('property-id'),
      ]) {
        final requests = await _open(
          tester,
          features: features,
          start: Builder(
            builder: (context) => TextButton(
              onPressed: () => context.push(path),
              child: const Text('Follow link'),
            ),
          ),
        );
        await tester.tap(find.text('Follow link'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            features == null
                ? 'Could not check whether this is available.'
                : 'Plans and promotions are not available. Listing your property and contacting people stay free.',
          ),
          findsOneWidget,
          reason: path,
        );
        expect(requests, isEmpty, reason: path);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  }

  testWidgets('owner can open promotions from an eligible property menu', (
    tester,
  ) async {
    final requests = await _open(tester, ownerMenu: true);
    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Promote property'));
    await tester.pumpAndSettle();
    expect(find.byType(PropertyBoostScreen), findsOneWidget);
    expect(
      requests.any(
        (request) =>
            request.path ==
            '/marketplace/properties/property-id/promotion-catalog',
      ),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'retries a reservation with the same key and disables repeat submission after success',
    (tester) async {
      final client = _Client();
      final dio = Dio();
      when(() => client.dio).thenReturn(dio);
      final keys = <String>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            if (request.path.endsWith('promotion-catalog')) {
              handler.resolve(
                Response(
                  requestOptions: request,
                  data: {
                    'data': {
                      'property': {'title': 'Kampala apartment'},
                      'included_boost': {
                        'can_reserve': true,
                        'remaining': 2,
                        'allowance': 2,
                        'duration_days': 1,
                        'resets_at': '2027-01-01T00:00:00Z',
                      },
                    },
                  },
                ),
              );
            } else if (request.method == 'GET') {
              expect(request.queryParameters['property'], 'property-id');
              handler.resolve(
                Response(requestOptions: request, data: {'data': []}),
              );
            } else {
              expect(
                request.path,
                '/marketplace/properties/property-id/included-boost',
              );
              keys.add(request.data['idempotency_key'] as String);
              if (keys.length == 1) {
                handler.reject(
                  DioException(
                    requestOptions: request,
                    type: DioExceptionType.connectionTimeout,
                  ),
                );
              } else {
                handler.resolve(
                  Response(requestOptions: request, data: {'data': {}}),
                );
              }
            }
          },
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            startRouterAt(const PropertyBoostScreen(propertyId: 'property-id')),
            dioClientProvider.overrideWithValue(client),
            authStateProvider.overrideWith((_) => _OwnerAuth()),
          ],
          child: const RoutedTestApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Use included boost'), 160);
      await Scrollable.ensureVisible(
        tester.element(find.text('Use included boost')),
        alignment: 0,
      );
      await tester.tap(find.text('Use included boost'));
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(
        tester.element(find.text('Use included boost')),
        alignment: 0,
      );
      await tester.tap(find.text('Use included boost'));
      await tester.pumpAndSettle();
      expect(keys.length, 2);
      expect(keys.first, keys.last);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Boost reserved'),
            )
            .onPressed,
        isNull,
      );
    },
  );
}
