import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/marketplace/screens/marketplace_catalog_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _CatalogClient implements DioClient {
  @override
  final Dio dio = Dio();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth() : super(AuthState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Catalog uses market prices and keeps checkout unavailable', (
    tester,
  ) async {
    final client = _CatalogClient();
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          final uganda = request.path.endsWith('/UG');
          final data = request.path == '/marketplace/countries'
              ? [
                  {'code': 'UG', 'name': 'Uganda'},
                  {'code': 'KE', 'name': 'Kenya'},
                ]
              : {
                  'country': {
                    'currency_symbol': uganda ? 'UGX' : 'KES',
                    'currency_decimals': uganda ? 0 : 2,
                  },
                  'offers': [
                    {
                      'name': 'Owner Plus',
                      'kind': 'owner_plan',
                      'price_minor': uganda ? 10000 : 25000,
                      'available_features': ['advanced_statistics'],
                      'terms': {
                        'active_listings': 10,
                        'monthly_boosts': 2,
                        'features': ['financial_reports', 'branding'],
                      },
                    },
                  ],
                  'configured_features': {'subscription_purchases': true},
                  'checkout_available': false,
                };
          handler.resolve(
            Response(requestOptions: request, data: {'data': data}),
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
        child: const MaterialApp(home: MarketplaceCatalogScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('UGX 10,000 / month'), findsOneWidget);
    expect(find.text('Enquiry and save statistics'), findsOneWidget);
    expect(
      find.textContaining('available when promotions launch'),
      findsOneWidget,
    );
    expect(find.textContaining('financial_reports'), findsNothing);
    expect(find.textContaining('branding'), findsNothing);
    expect(
      find.textContaining('Paid checkout is currently unavailable'),
      findsOneWidget,
    );

    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kenya').last);
    await tester.pumpAndSettle();

    expect(find.text('KES 250.00 / month'), findsOneWidget);
    expect(
      find.textContaining('Paid checkout is currently unavailable'),
      findsOneWidget,
    );
  });
}
