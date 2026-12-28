import 'dart:convert';
import 'dart:typed_data';
import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/admin/screens/admin_review_screen.dart';
import 'package:broker_app/features/admin/screens/admin_dashboard_screen.dart';
import 'package:broker_app/features/admin/screens/admin_property_list_screen.dart';
import 'package:broker_app/features/admin/screens/admin_lodging_list_screen.dart';
import 'package:broker_app/features/admin/screens/moderation_logs_screen.dart';
import 'package:broker_app/features/properties/screens/property_list_screen.dart';
import 'package:broker_app/core/auth/administration_access.dart';
import 'package:broker_app/features/admin/screens/user_management_screen.dart';
import 'package:broker_app/features/admin/widgets/request_deletion_dialog.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/profile/screens/profile_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/routed_app.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Client extends Mock implements DioClient {}

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth(User? user)
    : super(AuthState(user: user, isAuthenticated: user != null));
  void setAccount(User user) =>
      state = AuthState(user: user, isAuthenticated: true);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

User _user(int id, List<String> roles) => User(
  id: id,
  name: id == 1 ? 'Reviewing administrator' : 'Demo property owner',
  email: 'demo$id@example.test',
  preferredRole: roles.first,
  status: 'active',
  roles: roles,
  emailVerifiedAt: DateTime(2026),
  createdAt: DateTime(2020),
  updatedAt: DateTime(2026),
);

void main() {
  late _Client client;
  late List<RequestOptions> requests;
  late Map<String, dynamic> verification, deletion;
  late User target;
  bool fail = false;
  Map<String, dynamic>? propertyApprovalFailure;
  var propertyApproved = false;
  var ownerCaseSubmitted = true;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    requests = [];
    fail = false;
    propertyApprovalFailure = null;
    propertyApproved = false;
    ownerCaseSubmitted = true;
    target = _user(7, ['seller']);
    verification = {
      'id': 'case-1',
      'kind': 'identity',
      'status': 'pending',
      'submitted_by': 7,
      'applicant': {'id': 7, 'name': target.name, 'email': target.email},
      'documents': ['evidence-1'],
      'notes': 'Please verify my owner account.',
    };
    deletion = {
      'public_id': 'delete-1',
      'target_type': 'property',
      'target_key': 'property-1',
      'target_label': 'Demo property',
      'status': 'pending',
      'reason': 'Duplicate listing confirmed.',
      'requested_by': 2,
      'requester': {'name': 'Requesting admin'},
    };
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
    client = _Client();
    when(() => client.dio).thenReturn(dio);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          if (options.path == '/admin/properties/property-1/approve' &&
              propertyApprovalFailure != null) {
            handler.reject(
              DioException(
                requestOptions: options,
                response: Response(
                  requestOptions: options,
                  statusCode: 422,
                  data: propertyApprovalFailure,
                ),
                type: DioExceptionType.badResponse,
              ),
            );
            return;
          }
          if (fail && options.method != 'GET') {
            handler.reject(
              DioException(
                requestOptions: options,
                response: Response(
                  requestOptions: options,
                  statusCode: 409,
                  data: {'message': 'This request needs another review.'},
                ),
                type: DioExceptionType.badResponse,
              ),
            );
            return;
          }
          dynamic data;
          Headers? headers;
          if (options.path.contains('/documents/')) {
            data = Uint8List.fromList(
              base64Decode(
                'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
              ),
            );
            headers = Headers.fromMap({
              'content-type': ['application/octet-stream'],
            });
          } else if (options.path.endsWith('/verify-owner-in-person')) {
            propertyApproved = true;
            ownerCaseSubmitted = true;
            verification = {
              ...verification,
              'status': 'approved',
              'verification_method': 'in_person',
              'documents': <String>[],
            };
            data = {'data': verification};
          } else if (options.path.endsWith('/promote')) {
            target = target.copyWith(roles: [...target.roles, 'admin']);
            data = {'data': target.toJson()};
          } else if (options.path == '/marketplace/verifications') {
            data = {
              'data': [],
              'owner_verified': false,
              'contact_verified': {'email': true},
              'evidence_policy': {'version': 'v1', 'retention_days': 365},
            };
          } else if (options.path == '/properties' ||
              options.path == '/properties/promoted') {
            data = {
              'data': [],
              'meta': {
                'current_page': 1,
                'last_page': 1,
                'per_page': 20,
                'total': 0,
              },
            };
          } else if (options.path.contains('counters')) {
            data = <String, dynamic>{};
          } else if (options.path == '/admin/dashboard/stats') {
            data = {
              'users': {'total': 2, 'new_today': 0, 'brokers': 0},
              'properties': {
                'total': 1,
                'pending': 1,
                'approved': 0,
                'new_today': 0,
              },
              'lodgings': {
                'total': 0,
                'pending': 0,
                'approved': 0,
                'new_today': 0,
              },
            };
          } else if (options.path == '/admin/dashboard/analytics') {
            data = {
              'users': {'total': 2, 'daily_new': []},
              'properties': {
                'pending': 1,
                'daily_new': [],
                'daily_approved': [],
              },
              'lodgings': {'pending': 0, 'daily_new': [], 'daily_approved': []},
              'moderation': {'top_actions': []},
            };
          } else if (options.path == '/admin/properties') {
            final status = propertyApproved ? 'approved' : 'pending';
            data = {
              'data': [
                if (options.queryParameters['status'] == status)
                  {
                    'id': 'property-1',
                    'title': 'Demo property',
                    'status': status,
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
          } else if (options.path == '/admin/properties/property-1/approve') {
            propertyApproved = true;
            data = {
              'data': {
                'id': 'property-1',
                'title': 'Demo property',
                'status': 'approved',
              },
            };
          } else if (options.path == '/admin/users') {
            data = {
              'data': [target.toJson()],
              'meta': {
                'current_page': 1,
                'last_page': 1,
                'per_page': 20,
                'total': 1,
              },
            };
          } else if (options.path == '/admin/marketplace/verifications') {
            data = {
              'data': [if (ownerCaseSubmitted) verification],
              'last_page': 2,
              if (options.queryParameters['property'] != null)
                'owner_review': {
                  'owner': {
                    'id': target.id,
                    'name': target.name,
                    'email': target.email,
                    'phone': '+256700000007',
                    'status': target.status,
                    'email_verified_at': target.emailVerifiedAt
                        ?.toIso8601String(),
                  },
                  'property': {
                    'public_id': 'property-1',
                    'title': 'Demo property',
                    'city': 'Kampala',
                    'country': 'Uganda',
                  },
                  'owner_verified': propertyApproved,
                  'can_verify_in_person': target.id != 1 && !propertyApproved,
                  'can_review':
                      ownerCaseSubmitted &&
                      target.id != 1 &&
                      [
                        'pending',
                        'under_review',
                      ].contains(verification['status']),
                  'review_blocker': target.id == 1
                      ? 'A separate administrator must review your identity evidence.'
                      : ownerCaseSubmitted
                      ? null
                      : 'The owner has not submitted identity documents. Ask them to open Profile → My owner verification and submit their documents.',
                },
            };
          } else if (options.path == '/admin/deletion-requests') {
            data = {
              'data': [deletion],
              'last_page': 1,
            };
          } else if (options.method == 'PATCH') {
            final values = options.data as Map;
            if (options.path.contains('deletion-requests')) {
              deletion = {...deletion, 'status': values['status']};
            } else {
              verification = {...verification, 'status': values['status']};
              if (values['status'] == 'approved') propertyApproved = true;
            }
            data = {'data': {}};
          } else {
            data = {'data': {}};
          }
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: data,
              headers: headers,
            ),
          );
        },
      ),
    );
  });

  Future<void> open(
    WidgetTester tester,
    Widget screen, {
    bool superAdmin = false,
    bool guest = false,
    List<String>? roles,
    User? accountOverride,
    Brightness brightness = Brightness.light,
    double scale = 1,
    double width = 390,
  }) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          startRouterAt(screen),
          dioClientProvider.overrideWithValue(client),
          sharedPreferencesProvider.overrideWithValue(preferences),
          authStateProvider.overrideWith(
            (ref) => _Auth(
              accountOverride ??
                  (guest
                      ? null
                      : _user(
                          1,
                          roles ?? [superAdmin ? 'super_admin' : 'admin'],
                        )),
            ),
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
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        180,
        scrollable: find
            .byWidgetPredicate(
              (widget) =>
                  widget is Scrollable &&
                  widget.axisDirection == AxisDirection.down,
            )
            .first,
      );
    } else {
      await tester.ensureVisible(finder);
    }
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  for (final brightness in Brightness.values) {
    testWidgets(
      'super admin sees verification blocker and can review it in $brightness',
      (tester) async {
        propertyApprovalFailure = {
          'message': 'The given data was invalid.',
          'errors': {
            'verification': [
              'Approve the listing manager’s identity evidence.',
            ],
          },
        };
        await open(
          tester,
          const AdminPropertyListScreen(),
          superAdmin: true,
          brightness: brightness,
        );
        await tapVisible(tester, find.byTooltip('Approve property').first);
        await tapVisible(tester, find.widgetWithText(TextButton, 'Approve'));
        expect(
          find.text('Approve the listing manager’s identity evidence.'),
          findsOneWidget,
        );
        expect(find.textContaining('DioException'), findsNothing);
        expect(find.text("Property approved."), findsNothing);
        await tapVisible(tester, find.text('Review owner verification'));
        expect(find.byType(AdminReviewScreen), findsOneWidget);
        expect(find.text('Demo property owner'), findsOneWidget);
        expect(find.text(target.email!), findsOneWidget);
        expect(requests.last.queryParameters['property'], 'property-1');
        await tapVisible(
          tester,
          find.text('I reviewed all identity/supporting evidence'),
        );
        await tapVisible(tester, find.text('Approve owner'));
        await tester.pageBack();
        await tester.pumpAndSettle();
        // Identity approval can publish the listing; returning refreshes both tabs.
        expect(find.text('Demo property'), findsNothing);
        await tapVisible(tester, find.text('Approved'));
        expect(find.text('Demo property'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final brightness in Brightness.values) {
    testWidgets(
      'focused review shows an owner without documents in $brightness at larger text size',
      (tester) async {
        String? copiedText;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedText = (call.arguments as Map)['text'] as String;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        ownerCaseSubmitted = false;
        await open(
          tester,
          const AdminReviewScreen(propertyId: 'property-1'),
          superAdmin: true,
          brightness: brightness,
          scale: 2,
        );
        expect(find.text('Demo property owner'), findsOneWidget);
        expect(find.text(target.email!), findsOneWidget);
        await tapVisible(tester, find.text('Copy next steps'));
        expect(find.text("Next steps copied."), findsOneWidget);
        expect(copiedText, contains('Profile → My owner verification'));
        expect(find.text('Identity documents not submitted'), findsOneWidget);
        expect(find.text('Approve owner'), findsNothing);
        expect(find.text('No matching requests.'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final brightness in Brightness.values) {
    testWidgets(
      'super admin verifies in person with a reason and confirmation in $brightness',
      (tester) async {
        ownerCaseSubmitted = false;
        await open(
          tester,
          const AdminReviewScreen(propertyId: 'property-1'),
          superAdmin: true,
          brightness: brightness,
          scale: 1.5,
        );
        await tapVisible(tester, find.text('Verify owner in person'));
        final confirm = find.widgetWithText(
          FilledButton,
          'Confirm verification',
        );
        expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
        await tester.enterText(
          find.widgetWithText(TextField, 'Review reason'),
          'Met the owner during a site visit and confirmed their identity.',
        );
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
        await tapVisible(
          tester,
          find.text(
            'I reviewed this owner in person and confirm their identity.',
          ),
        );
        await tapVisible(tester, find.text('Confirm verification'));
        final posted = requests
            .where(
              (request) => request.path.endsWith('/verify-owner-in-person'),
            )
            .single;
        expect(posted.data['in_person_confirmed'], isTrue);
        expect(posted.data['reason'], contains('site visit'));
        expect(propertyApproved, isTrue);
        expect(find.byType(AlertDialog), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'regular admin never sees in-person override even when a response advertises it',
    (tester) async {
      ownerCaseSubmitted = false;
      await open(tester, const AdminReviewScreen(propertyId: 'property-1'));
      expect(find.text('Verify owner in person'), findsNothing);
      expect(requests.where((request) => request.method == 'POST'), isEmpty);
    },
  );

  testWidgets('failed in-person verification stays open and retryable', (
    tester,
  ) async {
    ownerCaseSubmitted = false;
    await open(
      tester,
      const AdminReviewScreen(propertyId: 'property-1'),
      superAdmin: true,
    );
    await tapVisible(tester, find.text('Verify owner in person'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Review reason'),
      'Confirmed the owner identity during an in-person meeting.',
    );
    await tapVisible(
      tester,
      find.text('I reviewed this owner in person and confirm their identity.'),
    );
    fail = true;
    await tapVisible(tester, find.text('Confirm verification'));
    expect(find.text('This request needs another review.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
    fail = false;
    await tapVisible(tester, find.text('Confirm verification'));
    expect(propertyApproved, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'focused review finds an owner already under review and approves the correct case',
    (tester) async {
      verification = {...verification, 'status': 'under_review'};
      await open(
        tester,
        const AdminReviewScreen(propertyId: 'property-1'),
        superAdmin: true,
      );
      expect(requests.first.queryParameters['property'], 'property-1');
      expect(requests.first.queryParameters.containsKey('status'), isFalse);
      expect(find.text('Demo property owner'), findsOneWidget);
      await tapVisible(
        tester,
        find.text('I reviewed all identity/supporting evidence'),
      );
      await tapVisible(tester, find.text('Approve owner'));
      expect(
        requests.where((request) => request.method == 'PATCH').single.path,
        '/admin/marketplace/verifications/case-1',
      );
      expect(find.text('This owner is verified'), findsOneWidget);
      expect(find.text('Approve owner'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('focused review cannot approve the reviewing administrator', (
    tester,
  ) async {
    target = _user(1, ['super_admin']);
    verification = {
      ...verification,
      'submitted_by': 1,
      'applicant': {'id': 1, 'name': target.name, 'email': target.email},
    };
    await open(
      tester,
      const AdminReviewScreen(propertyId: 'property-1'),
      superAdmin: true,
    );
    expect(find.text(target.name), findsOneWidget);
    expect(find.textContaining('A separate administrator'), findsWidgets);
    expect(find.text('Approve owner'), findsNothing);
    expect(find.text('Evidence 1'), findsNothing);
    expect(requests.where((request) => request.method == 'PATCH'), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'approval shows the actual listing limit error without verification controls',
    (tester) async {
      const message =
          'The owner has reached the active listing limit for this market.';
      propertyApprovalFailure = {
        'message': 'The given data was invalid.',
        'errors': {
          'listing_limit': [message],
        },
      };
      await open(tester, const AdminPropertyListScreen(), superAdmin: true);
      await tapVisible(tester, find.byTooltip('Approve property').first);
      await tapVisible(tester, find.widgetWithText(TextButton, 'Approve'));
      expect(find.text(message), findsOneWidget);
      expect(find.text('Review owner verification'), findsNothing);
      expect(find.textContaining('DioException'), findsNothing);
      await tapVisible(tester, find.text('Close'));
      expect(find.text('Demo property'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('super admin can approve an eligible property', (tester) async {
    await open(tester, const AdminPropertyListScreen(), superAdmin: true);
    await tapVisible(tester, find.byTooltip('Approve property').first);
    await tapVisible(tester, find.widgetWithText(TextButton, 'Approve'));
    expect(find.text("Property approved."), findsOneWidget);
    expect(find.text('Property could not be approved'), findsNothing);
    expect(find.text('Demo property'), findsNothing);
    expect(
      requests.where(
        (request) => request.path == '/admin/properties/property-1/approve',
      ),
      hasLength(1),
    );
    expect(tester.takeException(), isNull);
  });

  test('only active assigned staff roles grant administrative UI access', () {
    expect(canAccessAdministration(null), isFalse);
    expect(
      canAccessAdministration(
        _user(
          1,
          ['seller'],
        ).copyWith(preferredRole: 'admin', permissions: ['admin.verify_users']),
      ),
      isFalse,
    );
    expect(
      canAccessAdministration(_user(1, ['admin']).copyWith(status: 'banned')),
      isFalse,
    );
    expect(
      canAccessAdministration(
        _user(1, ['super_admin']).copyWith(status: 'suspended'),
      ),
      isFalse,
    );
  });

  for (final brightness in Brightness.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'dashboard cards stay compact and readable in $brightness at $scale',
        (tester) async {
          await open(
            tester,
            const AdminDashboardScreen(),
            brightness: brightness,
            scale: scale,
            width: 320,
          );
          final label = find.text('Total Users');
          await tester.scrollUntilVisible(
            label,
            160,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(label, findsOneWidget);
          if (scale == 1) {
            final card = find
                .ancestor(of: label, matching: find.byType(Container))
                .first;
            expect(tester.getSize(card).height, lessThan(120));
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'non-staff cannot directly open any administrative mobile screen',
    (tester) async {
      final nonStaff = _user(1, ['seller', 'host', 'professional', 'buyer'])
          .copyWith(
            preferredRole: 'admin',
            permissions: ['admin.verify_users', 'properties.approve'],
          );
      for (final screen in const [
        AdminDashboardScreen(),
        AdminReviewScreen(),
        AdminReviewScreen(propertyId: 'property-1'),
        AdminReviewScreen(deletions: true),
        UserManagementScreen(),
        AdminPropertyListScreen(),
        AdminLodgingListScreen(),
        ModerationLogsScreen(),
      ]) {
        await open(tester, screen, accountOverride: nonStaff);
        expect(find.text('Administrator access required'), findsOneWidget);
        expect(
          requests.where((request) => request.path.startsWith('/admin/')),
          isEmpty,
        );
      }
    },
  );

  testWidgets(
    'preferred admin role cannot expose the Properties header admin action',
    (tester) async {
      await open(
        tester,
        const PropertyListScreen(),
        accountOverride: _user(1, ['buyer']).copyWith(preferredRole: 'admin'),
      );
      expect(find.byTooltip('Admin dashboard'), findsNothing);
      expect(
        requests.where((request) => request.path.startsWith('/admin/')),
        isEmpty,
      );
    },
  );

  testWidgets(
    'role revocation closes the review UI without another admin request',
    (tester) async {
      await open(tester, const AdminReviewScreen());
      final before = requests.length;
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AdminReviewScreen)),
      );
      (container.read(authStateProvider.notifier) as _Auth).setAccount(
        _user(1, ['buyer']),
      );
      await tester.pumpAndSettle();
      expect(find.text('Administrator access required'), findsOneWidget);
      expect(requests.length, before);
      expect(find.text('Approve owner/review'), findsNothing);
    },
  );

  testWidgets(
    'owner can request personal verification without gaining review controls',
    (tester) async {
      await open(tester, const ProfileScreen(), roles: ['seller']);
      await tapVisible(tester, find.text('My owner verification'));
      expect(
        find.textContaining(
          'Submit your own documents for administrator review.',
        ),
        findsOneWidget,
      );
      expect(find.text('Approve owner/review'), findsNothing);
      expect(
        requests.where((request) => request.path.startsWith('/admin/')),
        isEmpty,
      );
    },
  );

  for (final role in ['admin', 'super_admin']) {
    testWidgets(
      '$role can reach owner review from Profile through Admin Dashboard',
      (tester) async {
        await open(tester, const ProfileScreen(), roles: [role]);
        await tapVisible(tester, find.text('Admin Dashboard'));
        expect(
          requests.any((request) => request.path == '/admin/dashboard/stats'),
          isTrue,
        );
        expect(find.text('Admin Dashboard'), findsOneWidget);
        await tapVisible(tester, find.text('Owner verification'));
        expect(
          requests.any(
            (request) => request.path == '/admin/marketplace/verifications',
          ),
          isTrue,
        );
        expect(find.text('Demo property owner'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final role in ['buyer', 'seller', 'guest']) {
    testWidgets('$role has no admin dashboard entry or admin requests', (
      tester,
    ) async {
      await open(
        tester,
        const ProfileScreen(),
        roles: [role],
        guest: role == 'guest',
      );
      expect(find.text('Admin Dashboard'), findsNothing);
      expect(
        requests.where((request) => request.path.startsWith('/admin/')),
        isEmpty,
      );
    });
  }

  for (final brightness in Brightness.values) {
    testWidgets(
      'owner evidence review works in $brightness at larger text size',
      (tester) async {
        await open(
          tester,
          const AdminReviewScreen(),
          brightness: brightness,
          scale: 2,
        );
        expect(requests.first.queryParameters['kind'], 'identity');
        await tapVisible(tester, find.text('Evidence 1'));
        expect(find.text('Private identity evidence'), findsOneWidget);
        expect(find.byType(Image), findsOneWidget);
        await tapVisible(tester, find.text('Close'));
        await tapVisible(
          tester,
          find.text('I reviewed all identity/supporting evidence'),
        );
        await tapVisible(tester, find.text('Approve owner/review'));
        expect(
          requests
              .where((request) => request.method == 'PATCH')
              .single
              .data['status'],
          'approved',
        );
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets(
      'super admin approves deletion in $brightness after explicit confirmation',
      (tester) async {
        await open(
          tester,
          const AdminReviewScreen(deletions: true),
          superAdmin: true,
          brightness: brightness,
          scale: 2,
        );
        await tapVisible(tester, find.text('Approve deletion'));
        expect(requests.where((request) => request.method == 'PATCH'), isEmpty);
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.widgetWithText(FilledButton, 'Approve deletion'),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          requests
              .where((request) => request.method == 'PATCH')
              .single
              .data['status'],
          'approved',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('ordinary admin cannot promote users or decide deletions', (
    tester,
  ) async {
    await open(tester, const UserManagementScreen());
    await tester.tap(find.byTooltip('Manage account'));
    await tester.pumpAndSettle();
    expect(find.text('Promote to admin'), findsNothing);
    expect(find.text('Request deletion'), findsOneWidget);
    await open(tester, const AdminReviewScreen(deletions: true));
    expect(find.text('Approve deletion'), findsNothing);
    expect(find.text('Reject'), findsNothing);
    expect(requests.where((request) => request.method != 'GET'), isEmpty);
  });

  testWidgets(
    'super admin promotes an existing account while retaining its owner role',
    (tester) async {
      await open(tester, const UserManagementScreen(), superAdmin: true);
      await tester.tap(find.byTooltip('Manage account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Promote to admin'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Promote'));
      await tester.pumpAndSettle();
      expect(
        requests.where((request) => request.path.endsWith('/7/promote')).length,
        1,
      );
      expect(target.roles, ['seller', 'admin']);
    },
  );

  testWidgets(
    'deletion request submits a reason and keeps failed requests retryable',
    (tester) async {
      await open(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => requestAdminDeletion(
                context,
                'lodging',
                'lodge-1',
                'Demo lodge',
              ),
              child: const Text('Request deletion'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Request deletion'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Submit request'),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byType(TextField),
        'Duplicate lodging record.',
      );
      await tester.pumpAndSettle();
      fail = true;
      await tester.tap(find.text('Submit request'));
      await tester.pumpAndSettle();
      expect(find.text('This request needs another review.'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Submit request'));
      await tester.pumpAndSettle();
      expect(requests.where((request) => request.method == 'POST').last.data, {
        'target_type': 'lodging',
        'target_key': 'lodge-1',
        'reason': 'Duplicate lodging record.',
      });
      expect(
        find.text('Deletion requested. Awaiting super-admin approval.'),
        findsOneWidget,
      );
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets('owner review pagination and type filters reach the server', (
    tester,
  ) async {
    await open(tester, const AdminReviewScreen());
    await tapVisible(tester, find.text('Next'));
    expect(requests.last.queryParameters['page'], 2);
    await tester.tap(find.text('Owner identity'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ownership').last);
    await tester.pumpAndSettle();
    expect(requests.last.queryParameters['page'], 1);
    expect(requests.last.queryParameters['kind'], 'ownership');
  });
}
