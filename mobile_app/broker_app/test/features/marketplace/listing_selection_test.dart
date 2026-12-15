import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/marketplace/screens/listing_selection_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth() : super(AuthState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client implements DioClient {
  @override
  final Dio dio = Dio();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final failFirst in [false, true]) {
    testWidgets(
      'selection confirms scoped updates and returns success; initial failure=$failFirst',
      (tester) async {
        final client = _Client();
        var writes = 0;
        bool? result;
        client.dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              expect(
                request.path,
                '/marketplace/subscriptions/listing-selection',
              );
              if (request.method == 'GET') {
                expect(request.queryParameters, {
                  'country': 'UG',
                  'organization': 'owners',
                });
                handler.resolve(
                  Response(
                    requestOptions: request,
                    data: {
                      'data': {
                        'limit': 1,
                        'properties': [
                          {'id': 'a', 'title': 'House', 'is_available': true},
                          {'id': 'b', 'title': 'Land', 'is_available': false},
                        ],
                      },
                    },
                  ),
                );
              } else {
                expect(request.method, 'PUT');
                expect(request.data, {
                  'country': 'UG',
                  'organization': 'owners',
                  'properties': ['b'],
                });
                writes++;
                if (failFirst && writes == 1) {
                  handler.reject(
                    DioException(
                      requestOptions: request,
                      type: DioExceptionType.badResponse,
                      response: Response(
                        requestOptions: request,
                        statusCode: 422,
                        data: {'message': 'Owner verification is required.'},
                      ),
                    ),
                  );
                } else {
                  handler.resolve(
                    Response(requestOptions: request, statusCode: 204),
                  );
                }
              }
            },
          ),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              dioClientProvider.overrideWithValue(client),
              authStateProvider.overrideWith((ref) => _Auth()),
            ],
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: FilledButton(
                    onPressed: () async {
                      result = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                          builder: (_) => const ListingSelectionScreen(
                            country: 'UG',
                            organization: 'owners',
                          ),
                        ),
                      );
                    },
                    child: const Text('Open selection'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open selection'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Land'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Review selection'),
              )
              .onPressed,
          isNull,
        );
        await tester.tap(find.text('House'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Review selection'));
        await tester.pumpAndSettle();
        expect(writes, 0);
        expect(
          find.textContaining('Other property records are preserved'),
          findsOneWidget,
        );
        await tester.tap(find.text('Back'));
        await tester.pumpAndSettle();
        expect(writes, 0);
        await tester.tap(find.text('Review selection'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save selection'));
        await tester.pumpAndSettle();
        if (failFirst) {
          expect(result, isNull);
          expect(find.text('Owner verification is required.'), findsOneWidget);
          expect(find.text('Selected 1 · current limit 1'), findsOneWidget);
          expect(
            tester
                .widget<CheckboxListTile>(
                  find.widgetWithText(CheckboxListTile, 'Land'),
                )
                .value,
            isTrue,
          );
          await tester.tap(find.text('Review selection'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Save selection'));
          await tester.pumpAndSettle();
        }
        expect(result, isTrue);
        expect(writes, failFirst ? 2 : 1);
        expect(find.text('Open selection'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final brightness in Brightness.values) {
    testWidgets(
      'unconfigured selection retries and fits enlarged text in $brightness',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final client = _Client();
        var requests = 0;
        client.dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              expect(request.method, 'GET');
              requests++;
              if (requests == 1) {
                handler.reject(DioException(requestOptions: request));
              } else {
                handler.resolve(
                  Response(
                    requestOptions: request,
                    data: {
                      'data': {
                        'limit': null,
                        'properties': [
                          {
                            'id': 'a',
                            'title':
                                'A long property name in the selected market',
                            'is_available': false,
                          },
                        ],
                      },
                    },
                  ),
                );
              }
            },
          ),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              dioClientProvider.overrideWithValue(client),
              authStateProvider.overrideWith((ref) => _Auth()),
            ],
            child: MaterialApp(
              theme: ThemeData(brightness: brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: const ListingSelectionScreen(country: 'UG'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Could not load listings.'), findsOneWidget);
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.textContaining('not configured'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Review selection'),
              )
              .onPressed,
          isNull,
        );
        expect(requests, 2);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
