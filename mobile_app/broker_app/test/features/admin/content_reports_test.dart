import 'package:broker_app/app/routes.dart';
import 'package:broker_app/features/admin/data/admin_repository.dart';
import 'package:broker_app/features/admin/models/content_report.dart';
import 'package:broker_app/features/admin/providers/admin_dashboard_provider.dart';
import 'package:broker_app/features/admin/screens/content_reports_screen.dart';
import 'package:broker_app/features/notifications/models/activity_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/routed_app.dart';

class _Admin extends Mock implements AdminRepository {}

ContentReport _report(String id, {String type = 'message'}) =>
    ContentReport.fromJson({
      'public_id': id,
      'subject_type': type,
      'reason': 'harassment',
      'details': 'Threatened me',
      'status': 'pending',
      'action_taken': null,
      'resolution': null,
      'content': {'title': null, 'text': 'Nasty words', 'image_url': null},
      'reporter': 'Alex',
      'author': {'id': 4, 'name': 'Sam', 'status': 'active', 'reports': 3},
      'reviewer': null,
      'created_at': '2026-12-29T10:00:00Z',
    });

void main() {
  late _Admin admin;
  setUpAll(() => registerFallbackValue(ReportDecision.dismiss));
  setUp(() {
    admin = _Admin();
    when(
      () => admin.fetchContentReports(
        closed: any(named: 'closed'),
        page: any(named: 'page'),
        reportId: any(named: 'reportId'),
      ),
    ).thenAnswer((_) async => (reports: [_report('r1')], hasMore: false));
  });

  Future<void> open(
    WidgetTester tester, {
    List<String> roles = const ['admin'],
    String? reportId,
  }) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminRepositoryProvider.overrideWithValue(admin),
          signedInAccount(roles: roles),
        ],
        child: MaterialApp(home: ContentReportsScreen(reportId: reportId)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the report with what was posted and by whom', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Message · Harassment'), findsOneWidget);
    expect(find.text('Nasty words'), findsOneWidget);
    expect(find.text('“Threatened me”'), findsOneWidget);
    expect(find.textContaining('Sam (active) · 3 reports'), findsOneWidget);
  });

  testWidgets('a decision needs a reason and is sent', (tester) async {
    when(
      () => admin.reviewContentReport(any(), any(), any()),
    ).thenAnswer((_) async {});
    await open(tester);
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove the content'));
    await tester.pumpAndSettle();
    FilledButton save() =>
        tester.widget(find.widgetWithText(FilledButton, 'Save decision'));
    expect(save().onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'Harassment');
    await tester.pump();
    await tester.tap(find.text('Save decision'));
    await tester.pumpAndSettle();
    verify(
      () =>
          admin.reviewContentReport('r1', ReportDecision.remove, 'Harassment'),
    ).called(1);
    expect(find.text('Review report'), findsNothing);
  });

  testWidgets('people without staff access see nothing', (tester) async {
    await open(tester, roles: ['seller']);
    expect(find.text('Administrator access required'), findsOneWidget);
    verifyNever(() => admin.fetchContentReports());
  });

  testWidgets('a notification opens its own report', (tester) async {
    expect(
      activityTargetLocation(const (kind: 'report', id: 'r1')),
      AppRoutes.adminReports(report: 'r1'),
    );
    await open(tester, reportId: 'r1');
    verify(
      () => admin.fetchContentReports(closed: false, page: 1, reportId: 'r1'),
    ).called(1);
    expect(find.text('Closed'), findsNothing);
  });
}
