import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/marketplace/providers/verification_providers.dart';
import 'package:broker_app/features/marketplace/repositories/dio_verification_repository.dart';
import 'package:broker_app/features/marketplace/screens/marketplace_verification_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'verification_repository_test.dart' show overviewJson;

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth() : super(AuthState());
  void account(int id) => state = AuthState(
    isAuthenticated: true,
    user: User(
      id: id,
      name: 'Owner',
      preferredRole: 'owner',
      status: 'active',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _picker = MethodChannel('plugins.flutter.io/image_picker');

void main() {
  late Dio dio;
  late List<RequestOptions> requests;
  late Object? Function(RequestOptions) reply;
  late _Auth auth;

  setUp(() {
    dio = Dio();
    requests = [];
    auth = _Auth()..account(1);
    reply = (_) => overviewJson(cases: const []);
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
    var picked = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_picker, (call) async {
          picked++;
          return 'evidence-$picked.jpg';
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_picker, null);
    dio.close(force: true);
  });

  Widget app(Widget home, {double textScale = 1, Brightness? brightness}) =>
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) => auth),
          verificationRepositoryProvider.overrideWithValue(
            DioVerificationRepository(
              dio,
              readFile: (file) async =>
                  MultipartFile.fromString('image', filename: file.name),
            ),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(brightness: brightness ?? Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: home,
        ),
      );

  Iterable<String> paths() => requests.map((r) => '${r.method} ${r.path}');

  Future<void> scrollTo(WidgetTester tester, Finder finder) =>
      tester.scrollUntilVisible(
        finder,
        150,
        scrollable: find.byType(Scrollable).first,
      );

  testWidgets('email verification sends a code then marks the contact', (
    tester,
  ) async {
    reply = (_) =>
        overviewJson(cases: const [], contacts: const {'email': false});
    await tester.pumpWidget(app(const MarketplaceVerificationScreen()));
    await tester.pumpAndSettle();
    reply = (_) => {'message': 'ok'};
    await tester.tap(find.text('Send verification code'));
    await tester.pumpAndSettle();
    expect(find.text('Code sent.'), findsOneWidget);
    final verify = find.widgetWithText(OutlinedButton, 'Verify contact');
    expect(tester.widget<OutlinedButton>(verify).onPressed, isNull);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pump();
    await tester.tap(verify);
    await tester.pumpAndSettle();
    expect(find.text('Email verified'), findsOneWidget);
    expect(requests.last.data, {'channel': 'email', 'code': '123456'});
  });

  testWidgets('a stale consent version asks for agreement again', (
    tester,
  ) async {
    await tester.pumpWidget(app(const MarketplaceVerificationScreen()));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Submit evidence'));
    await tester.tap(find.text('Add photo (0/4)'));
    await tester.pumpAndSettle();
    expect(find.text('Add photo (1/4)'), findsOneWidget);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    reply = (request) => request.method == 'POST'
        ? DioException(
            requestOptions: request,
            type: DioExceptionType.badResponse,
            response: Response(
              requestOptions: request,
              statusCode: 422,
              data: {
                'message': 'The evidence policy was updated.',
                'errors': {
                  'consent_version': ['The evidence policy was updated.'],
                },
              },
            ),
          )
        : overviewJson(
            cases: const [],
            policy: const {'version': 'v3', 'retention_days': 30},
          );
    await tester.tap(find.text('Submit evidence'));
    await tester.pumpAndSettle();
    expect(find.text('The evidence policy was updated.'), findsOneWidget);
    expect(
      find.textContaining('Evidence is retained for 30 days'),
      findsOneWidget,
    );
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isFalse,
    );
    expect(find.text('Add photo (1/4)'), findsOneWidget, reason: 'kept');
    final form = requests.firstWhere((r) => r.method == 'POST').data;
    expect(Map.fromEntries((form as FormData).fields)['consent_version'], 'v2');
  });

  testWidgets('listing evidence follows the server rule and its retry', (
    tester,
  ) async {
    var failRule = true;
    reply = (request) {
      if (request.path.startsWith('/marketplace/ownership-requirements')) {
        if (failRule) {
          return DioException(
            requestOptions: request,
            type: DioExceptionType.connectionTimeout,
          );
        }
        return {
          'data': {
            'minimum_documents': 2,
            'maximum_documents': 4,
            'accepted_evidence': ['Land title'],
            'instructions': 'Show the title and the site.',
          },
        };
      }
      return request.method == 'POST'
          ? {'data': {}}
          : overviewJson(cases: const []);
    };
    await tester.pumpWidget(
      app(
        const MarketplaceVerificationScreen(
          kind: 'property',
          subject: 'property-1',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not load evidence requirements.'), findsOneWidget);
    failRule = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Show the title and the site.'), findsOneWidget);
    expect(find.text('• Land title'), findsOneWidget);
    expect(
      find.text('Choose 2 to 4 clear photos of supporting evidence.'),
      findsOneWidget,
    );
    await scrollTo(tester, find.text('Submit evidence'));
    await tester.tap(find.text('Add photo (0/4)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    final submit = find.widgetWithText(FilledButton, 'Submit evidence');
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.tap(find.text('Add photo (1/4)'));
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Evidence submitted.'), findsOneWidget);
    expect(find.text('Add photo (0/4)'), findsOneWidget);
    final form = requests.firstWhere((r) => r.method == 'POST').data;
    expect(Map.fromEntries((form as FormData).fields), {
      'kind': 'property',
      'consent': '1',
      'consent_version': 'v2',
      'subject': 'property-1',
    });
    expect(form.files.map((f) => f.value.filename), [
      'evidence-1.jpg',
      'evidence-2.jpg',
    ]);
    expect(
      paths().where((p) => p == 'GET /marketplace/verifications'),
      hasLength(2),
      reason: 'status refreshed after submission',
    );
  });

  testWidgets('changing accounts reloads status for the new account', (
    tester,
  ) async {
    reply = (_) => overviewJson(ownerVerified: true, cases: const []);
    await tester.pumpWidget(app(const MarketplaceVerificationScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('no repeat owner verification'), findsOneWidget);
    reply = (_) => overviewJson(cases: const []);
    auth.account(2);
    await tester.pumpAndSettle();
    expect(find.textContaining('no repeat owner verification'), findsNothing);
    expect(find.text('Submit evidence'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('verification fits enlarged text in $brightness', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      reply = (_) => overviewJson(contacts: const {'email': false});
      await tester.pumpWidget(
        app(
          const MarketplaceVerificationScreen(),
          textScale: 2,
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();
      await scrollTo(tester, find.text('Photo was blurred'));
      expect(tester.takeException(), isNull);
    });
  }
}
