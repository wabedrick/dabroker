import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/admin/data/dio_admin_review_repository.dart';
import 'package:broker_app/features/admin/providers/admin_review_providers.dart';
import 'package:broker_app/features/admin/screens/admin_review_screen.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'admin_review_repository_test.dart' show caseJson;

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth()
    : super(
        AuthState(
          isAuthenticated: true,
          user: User(
            id: 1,
            name: 'Reviewer',
            preferredRole: 'admin',
            status: 'active',
            roles: const ['admin'],
            createdAt: DateTime(2026),
            updatedAt: DateTime(2026),
          ),
        ),
      );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Dio dio;
  late List<RequestOptions> requests;
  late Object? Function(RequestOptions) reply;
  setUp(() {
    dio = Dio();
    requests = [];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          final data = reply(request);
          if (data is DioException) {
            handler.reject(data);
          } else {
            handler.resolve(Response(requestOptions: request, data: data));
          }
        },
      ),
    );
  });
  tearDown(() => dio.close(force: true));

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) => _Auth()),
          adminReviewRepositoryProvider.overrideWithValue(
            DioAdminReviewRepository(dio),
          ),
        ],
        child: const MaterialApp(home: AdminReviewScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('a refused decision stays on its card for a manual retry', (
    tester,
  ) async {
    var refuse = true;
    reply = (request) {
      if (request.method == 'PATCH' && refuse) {
        return DioException(
          requestOptions: request,
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: request,
            statusCode: 409,
            data: {'message': 'This request needs another review.'},
          ),
        );
      }
      return request.method == 'PATCH'
          ? {'data': {}}
          : {
              'data': [caseJson()],
            };
    };
    await open(tester);
    await tapVisible(
      tester,
      find.text('I reviewed all identity/supporting evidence'),
    );
    await tapVisible(tester, find.text('Approve owner/review'));
    expect(find.text('This request needs another review.'), findsOneWidget);
    expect(find.text('Decision saved.'), findsNothing);
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isTrue,
      reason: 'the reviewer does not have to repeat their checks',
    );
    refuse = false;
    await tapVisible(tester, find.text('Approve owner/review'));
    expect(find.text('Decision saved.'), findsOneWidget);
    expect(requests.where((r) => r.method == 'PATCH'), hasLength(2));
    expect(
      requests.where((r) => r.method == 'GET'),
      hasLength(2),
      reason: 'only the saved decision reloads the queue',
    );
  });

  testWidgets('PDF evidence points the reviewer to the website', (
    tester,
  ) async {
    reply = (request) => request.path.contains('/documents/')
        ? '%PDF-1.7 sample'.codeUnits
        : {
            'data': [caseJson()],
          };
    await open(tester);
    await tapVisible(tester, find.text('Evidence 2'));
    expect(requests.last.path, endsWith('/case-1/documents/evidence-2'));
    expect(find.text('PDF evidence'), findsOneWidget);
    expect(find.textContaining('Review this PDF from the website'), findsOne);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('a malformed queue shows a safe retryable error', (tester) async {
    var malformed = true;
    reply = (_) => malformed
        ? {
            'data': [
              {'kind': 'identity'},
            ],
          }
        : {
            'data': [caseJson()],
          };
    await open(tester);
    expect(find.text('Could not load requests'), findsOneWidget);
    expect(
      find.text('Could not read the review details. Refresh and try again.'),
      findsOneWidget,
    );
    malformed = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Demo owner'), findsOneWidget);
  });
}
