import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/marketplace/screens/marketplace_verification_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements DioClient {}

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth() : super(AuthState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('shows the server retention policy before accepting evidence', (
    tester,
  ) async {
    final client = _Client();
    final dio = Dio();
    when(() => client.dio).thenReturn(dio);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          handler.resolve(
            Response(
              requestOptions: request,
              data: {
                'owner_verified': false,
                'data': [],
                'contact_verified': {'phone': true, 'email': false},
                'evidence_policy': {'version': 'v2', 'retention_days': 90},
              },
            ),
          );
        },
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioClientProvider.overrideWithValue(client),
          authStateProvider.overrideWith((ref) => _Auth()),
        ],
        child: const MaterialApp(home: MarketplaceVerificationScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Evidence is retained for 90 days'),
      findsOneWidget,
    );
    expect(find.textContaining('not a legal guarantee'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Submit evidence'),
      150,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .first,
    );
    await tester.pumpAndSettle();
    final submit = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Submit evidence'),
    );
    expect(submit.onPressed, isNull);
  });
  testWidgets('verified owners are not asked to verify each property again', (
    tester,
  ) async {
    final client = _Client();
    final dio = Dio();
    when(() => client.dio).thenReturn(dio);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          handler.resolve(
            Response(
              requestOptions: request,
              data: {
                'owner_verified': true,
                'data': [],
                'contact_verified': {'email': true},
                'evidence_policy': {'version': 'v2', 'retention_days': 90},
              },
            ),
          );
        },
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dioClientProvider.overrideWithValue(client),
          authStateProvider.overrideWith((ref) => _Auth()),
        ],
        child: const MaterialApp(home: MarketplaceVerificationScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('no repeat owner verification'), findsOneWidget);
    expect(find.text('Submit evidence'), findsNothing);
    await tester.tap(find.text('Update identity documents (optional)'));
    await tester.pumpAndSettle();
    expect(find.text('Submit evidence'), findsOneWidget);
  });
  testWidgets(
    'pending owners can check status without being asked to submit again',
    (tester) async {
      final client = _Client();
      final dio = Dio();
      when(() => client.dio).thenReturn(dio);
      var approved = false;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            handler.resolve(
              Response(
                requestOptions: request,
                data: {
                  'owner_verified': approved,
                  'data': [
                    {
                      'kind': 'identity',
                      'status': approved ? 'approved' : 'pending',
                    },
                  ],
                  'contact_verified': {'email': true},
                  'evidence_policy': {'version': 'v2', 'retention_days': 90},
                },
              ),
            );
          },
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dioClientProvider.overrideWithValue(client),
            authStateProvider.overrideWith((ref) => _Auth()),
          ],
          child: const MaterialApp(home: MarketplaceVerificationScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Owner verification is under review'),
        findsOneWidget,
      );
      expect(find.text('Submit evidence'), findsNothing);
      approved = true;
      await tester.tap(find.byTooltip('Check verification status'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('no repeat owner verification'),
        findsOneWidget,
      );
    },
  );
}
