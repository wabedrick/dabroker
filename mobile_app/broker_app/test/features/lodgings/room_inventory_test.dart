import 'dart:convert';
import 'dart:typed_data';
import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/lodging_room.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/lodgings/models/lodging_inventory.dart';
import 'package:broker_app/features/lodgings/screens/lodging_detail_screen.dart';
import 'package:broker_app/features/lodgings/widgets/lodging_inventory_panel.dart';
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

class Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  Auth()
    : super(
        AuthState(
          user: User(
            id: 1,
            name: 'Guest',
            preferredRole: 'buyer',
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

class Adapter implements HttpClientAdapter {
  int gets = 0;
  bool offline = false;
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    gets++;
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    return ResponseBody.fromString(
      jsonEncode({'available_rooms': gets}),
      200,
      headers: {
        'content-type': ['application/json'],
        'cache-control': ['public, max-age=3600'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'fresh availability bypasses even a cacheable response and never falls back offline',
    () async {
      final adapter = Adapter();
      final client = DioClient(
        baseUrl: 'https://example.invalid/api/v1',
        tokenGetter: () async => null,
        httpClientAdapter: adapter,
      );
      expect(
        (await client.dio.get(
          '/lodgings/stay/availability',
        )).data['available_rooms'],
        1,
      );
      expect(
        (await client.dio.get(
          '/lodgings/stay/availability',
        )).data['available_rooms'],
        2,
      );
      adapter.offline = true;
      await expectLater(
        client.dio.get('/lodgings/stay/availability'),
        throwsA(isA<DioException>()),
      );
      client.dio.close(force: true);
    },
  );
  test(
    'inventory accepts numeric strings and never treats missing or invalid counts as available',
    () {
      expect(
        LodgingInventory.fromJson({
          'available_rooms': '3',
          'rooms': [
            {'id': 'double', 'available_rooms': '1'},
          ],
        }).rooms['double'],
        1,
      );
      for (final value in [null, -1, double.nan, 1.5, 'invalid']) {
        expect(
          () => LodgingInventory.fromJson({'available_rooms': value}),
          throwsFormatException,
        );
      }
    },
  );
  for (final brightness in Brightness.values) {
    testWidgets(
      'inventory and sold-out messages fit large text in $brightness',
      (tester) async {
        tester.view.physicalSize = const Size(320, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var changed = 0, refreshed = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: LodgingInventoryPanel(
                  dates: DateTimeRange(
                    start: DateTime(2026, 12, 20),
                    end: DateTime(2026, 12, 22),
                  ),
                  loading: false,
                  availableRooms: 0,
                  onChooseDates: () => changed++,
                  onRefresh: () => refreshed++,
                ),
              ),
            ),
          ),
        );
        expect(find.text('Sold out for these dates'), findsOneWidget);
        await tester.ensureVisible(find.text('Change dates'));
        await tester.tap(find.text('Change dates'));
        await tester.ensureVisible(find.text('Refresh availability'));
        await tester.tap(find.text('Refresh availability'));
        expect(changed, 1);
        expect(refreshed, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'customer room type counts refresh after confirmation and limit booking to that type',
    (tester) async {
      final client = Client();
      var doubles = 1;
      const room = LodgingRoom(
        id: 'double',
        name: 'Standard double',
        roomType: 'Double',
        quantity: 3,
        capacity: 2,
        price: 100000,
        currency: 'UGX',
        isAvailable: true,
      );
      const stay = Lodging(
        id: 'stay',
        title: 'Demo hotel',
        hostId: 2,
        totalRooms: 5,
        isAvailable: true,
        rooms: [room],
      );
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            final data = request.path.endsWith('/availability')
                ? {
                    'available_rooms': doubles + 2,
                    'rooms': [
                      {'id': 'double', 'available_rooms': doubles},
                    ],
                  }
                : request.path == '/lodgings/stay'
                ? {'data': stay.toJson()}
                : {'data': []};
            handler.resolve(
              Response(requestOptions: request, statusCode: 200, data: data),
            );
          },
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioClientProvider.overrideWithValue(client),
            authStateProvider.overrideWith((ref) => Auth()),
          ],
          child: const MaterialApp(
            home: LodgingDetailScreen(lodgingId: 'stay'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final vertical = find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Standard double'),
        250,
        scrollable: vertical,
      );
      await tester.pumpAndSettle();
      expect(find.text('1 room available for these dates'), findsOneWidget);
      await tester.ensureVisible(find.text('Book this room'));
      await tester.tap(find.text('Book this room'));
      await tester.pumpAndSettle();
      expect(find.text('Standard double: 1 available'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == 'More rooms',
              ),
            )
            .onPressed,
        isNull,
      );
      Navigator.of(tester.element(find.byTooltip('More rooms'))).pop();
      await tester.pumpAndSettle();
      doubles = 0;
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text('Sold out for these dates'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
      client.dio.close(force: true);
      expect(tester.takeException(), isNull);
    },
  );
}
