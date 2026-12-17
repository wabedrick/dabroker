import 'package:broker_app/features/marketplace/models/listing_organization.dart';
import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/marketplace/screens/organizations_screen.dart';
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
  testWidgets('a listing can switch between an authorized organization and personal ownership', (tester) async {
    final client = _Client();
    final dio = Dio();
    when(() => client.dio).thenReturn(dio);
    dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      expect(request.path, '/marketplace/organizations');
      handler.resolve(Response(requestOptions: request, data: {
        'data': [
          {'id': 'org-a', 'legal_name': 'Approved Homes', 'can_list': true},
          {'id': 'org-b', 'legal_name': 'Pending Homes', 'can_list': false},
        ],
      }));
    }));
    ListingOrganization? selected;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dioClientProvider.overrideWithValue(client),
        authStateProvider.overrideWith((ref) => _Auth()),
      ],
      child: MaterialApp(home: Scaffold(body: StatefulBuilder(
        builder: (context, setState) => ListingOwnerField(
          value: selected, onChanged: (value) => setState(() => selected = value),
        ),
      ))),
    ));
    await tester.tap(find.text('Property owner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pending Homes'));
    await tester.pumpAndSettle();
    expect(selected, isNull);
    expect(find.text('Approved Homes'), findsOneWidget);
    await tester.tap(find.text('Approved Homes'));
    await tester.pumpAndSettle();
    expect(selected?.id, 'org-a');
    await tester.tap(find.byTooltip('Switch to personal ownership'));
    await tester.pumpAndSettle();
    expect(selected, isNull);
    expect(find.text('I own this property'), findsOneWidget);
  });
}
