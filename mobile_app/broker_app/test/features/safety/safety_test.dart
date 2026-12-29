import 'dart:async';

import 'package:broker_app/core/errors/request_failure.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/safety/models/blocked_person.dart';
import 'package:broker_app/features/safety/models/report_subject.dart';
import 'package:broker_app/features/safety/providers/safety_providers.dart';
import 'package:broker_app/features/safety/repositories/safety_repository.dart';
import 'package:broker_app/features/safety/screens/blocked_people_screen.dart';
import 'package:broker_app/features/safety/widgets/policy_agreement.dart';
import 'package:broker_app/features/safety/widgets/report_sheet.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/routed_app.dart';

class _Safety implements SafetyRepository {
  final calls = <String>[];
  Object? failure;
  Completer<void>? hold;
  var people = [
    const BlockedPerson(userId: 7, name: 'Pat Okello'),
    const BlockedPerson(userId: 8, name: 'Sam'),
  ];

  Future<void> _call(String name) async {
    calls.add(name);
    await hold?.future;
    if (failure != null) throw failure!;
  }

  @override
  Future<String> report(
    ReportSubject subject,
    ReportReason reason, {
    String? details,
  }) async {
    await _call('${subject.type} ${subject.id} ${reason.name} $details');
    return 'Thank you. Our team will review it.';
  }

  @override
  Future<void> block(int userId) => _call('block $userId');
  @override
  Future<void> unblock(int userId) async {
    await _call('unblock $userId');
    people = [...people.where((person) => person.userId != userId)];
  }

  @override
  Future<List<BlockedPerson>> blockedPeople() async => people;
  @override
  Future<void> acceptPolicies() => _call('accept');
}

void main() {
  late _Safety safety;
  setUp(() => safety = _Safety());

  Future<void> open(
    WidgetTester tester,
    Widget home, {
    bool signedIn = true,
  }) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          safetyRepositoryProvider.overrideWithValue(safety),
          if (signedIn)
            signedInAccount()
          else
            authStateProvider.overrideWith((ref) => _SignedOut()),
        ],
        child: MaterialApp(home: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  Widget action(void Function(BuildContext, WidgetRef) onPressed) => Scaffold(
    body: Consumer(
      builder: (context, ref, _) => TextButton(
        onPressed: () => onPressed(context, ref),
        child: const Text('Go'),
      ),
    ),
  );

  final report = action(
    (context, ref) =>
        reportContent(context, ref, const ReportSubject.photo('m-1')),
  );
  FilledButton send(WidgetTester tester) => tester.widget(
    find.ancestor(
      of: find.text('Send report'),
      matching: find.byType(FilledButton),
    ),
  );

  testWidgets('a report needs a reason, and words for "something else"', (
    tester,
  ) async {
    await open(tester, report);
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    for (final reason in ReportReason.values) {
      expect(find.text(reason.label), findsOneWidget);
    }
    expect(send(tester).onPressed, isNull);
    await tester.tap(find.text('Something else'));
    await tester.pump();
    expect(send(tester).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'Not their photo');
    await tester.pump();
    await tester.ensureVisible(find.text('Send report'));
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();
    expect(safety.calls, ['photo m-1 other Not their photo']);
    expect(find.text('Send report'), findsNothing);
    expect(find.text('Thank you. Our team will review it.'), findsOneWidget);
  });

  testWidgets('a failed report keeps what was written', (tester) async {
    safety.failure = const RequestFailure('Too many reports.');
    await open(tester, report);
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spam'));
    await tester.enterText(find.byType(TextField), 'Same text everywhere');
    await tester.pump();
    await tester.ensureVisible(find.text('Send report'));
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();
    expect(find.text('Too many reports.'), findsOneWidget);
    expect(find.text('Same text everywhere'), findsOneWidget);
  });

  testWidgets('signed-out people are asked to sign in first', (tester) async {
    await open(tester, report, signedIn: false);
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to report this photo.'), findsOneWidget);
    expect(find.text('Send report'), findsNothing);
  });

  testWidgets('blocking asks first and reports the result', (tester) async {
    bool? blocked;
    await open(
      tester,
      action(
        (context, ref) async =>
            blocked = await blockPerson(context, ref, userId: 7, name: 'Pat'),
      ),
    );
    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(blocked, isFalse);
    expect(safety.calls, isEmpty);

    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Block'));
    await tester.pumpAndSettle();
    expect(blocked, isTrue);
    expect(safety.calls, ['block 7']);
    expect(find.text('Pat is blocked.'), findsOneWidget);
  });

  testWidgets('blocked people can be unblocked', (tester) async {
    await open(tester, const BlockedPeopleScreen());
    await tester.tap(find.text('Unblock').first);
    await tester.pumpAndSettle();
    expect(safety.calls, ['unblock 7']);
    expect(find.text('Pat Okello'), findsNothing);
    expect(find.text('Sam'), findsOneWidget);
  });

  testWidgets('the agreement opens from anywhere and records the answer', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    late WidgetRef ref;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          safetyRepositoryProvider.overrideWithValue(safety),
          signedInAccount(),
        ],
        child: MaterialApp(
          navigatorKey: navigator,
          builder: (context, child) =>
              PolicyAgreementHost(navigatorKey: navigator, child: child!),
          home: Consumer(
            builder: (context, value, _) {
              ref = value;
              return const Scaffold();
            },
          ),
        ),
      ),
    );
    final declined = ref.read(policyPromptProvider).request();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(await declined, isFalse);
    expect(safety.calls, isEmpty);

    safety.failure = const RequestFailure('No connection.');
    final accepted = ref.read(policyPromptProvider).request();
    await tester.pumpAndSettle();
    await tester.tap(find.text('I agree'));
    await tester.pumpAndSettle();
    expect(find.text('No connection.'), findsOneWidget);
    safety.failure = null;
    await tester.tap(find.text('I agree'));
    await tester.pumpAndSettle();
    expect(await accepted, isTrue);
    expect(find.text('Before you post'), findsNothing);
  });

  test('sends what the server expects', () async {
    final requests = <RequestOptions>[];
    final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid'))
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add(options);
            final page = options.queryParameters['page'];
            handler.resolve(
              Response(
                requestOptions: options,
                data: switch (options.path) {
                  '/policies' => <String, dynamic>{
                    'data': {'version': '2026-12-29'},
                  },
                  '/blocks' when options.method == 'GET' => <String, dynamic>{
                    'data': [
                      {'user_id': page, 'name': 'Person $page', 'avatar': ''},
                    ],
                    'last_page': 2,
                  },
                  _ => <String, dynamic>{'message': 'Received.'},
                },
              ),
            );
          },
        ),
      );
    final repository = DioSafetyRepository(dio);

    expect(
      await repository.report(
        ReportSubject.review(3),
        ReportReason.harassment,
        details: '  ',
      ),
      'Received.',
    );
    expect(requests.single.data, {
      'type': 'review',
      'id': '3',
      'reason': 'harassment',
    });
    final people = await repository.blockedPeople();
    expect([for (final person in people) person.userId], [1, 2]);
    await repository.acceptPolicies();
    expect(requests.last.path, '/policies/accept');
    expect(requests.last.data, {'version': '2026-12-29'});
  });
}

class _SignedOut extends StateNotifier<AuthState> implements AuthStateNotifier {
  _SignedOut() : super(AuthState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
