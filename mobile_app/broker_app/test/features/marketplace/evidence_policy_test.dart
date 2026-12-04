import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/marketplace/screens/marketplace_verification_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Client extends Mock implements DioClient {}

void main() {
  testWidgets('shows the server retention policy before accepting evidence', (tester) async {
    final client = _Client();
    final dio = Dio();
    when(() => client.dio).thenReturn(dio);
    dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      handler.resolve(Response(requestOptions: request, data: {
        'data': [],
        'contact_verified': {'phone': true, 'email': false},
        'evidence_policy': {'version': 'v2', 'retention_days': 90},
      }));
    }));
    await tester.pumpWidget(ProviderScope(
      overrides: [dioClientProvider.overrideWithValue(client)],
      child: const MaterialApp(home: MarketplaceVerificationScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Evidence is retained for 90 days'), findsOneWidget);
    expect(find.textContaining('not a legal guarantee'), findsOneWidget);
    final submit = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Submit evidence'));
    expect(submit.onPressed, isNull);
  });
}
