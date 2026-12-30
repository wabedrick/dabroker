import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_features_provider.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Client implements DioClient {
  @override
  final Dio dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('plans stay off unless the server clearly says they are on', () async {
    for (final (answer, expected) in <(Object?, bool)>[
      (
        {
          'data': {'online_payments': false, 'digital_purchases': true},
        },
        true,
      ),
      (
        {
          'data': {'online_payments': true, 'digital_purchases': false},
        },
        false,
      ),
      (
        {
          'data': {'digital_purchases': 'yes'},
        },
        false,
      ),
      ('<html>', false),
      (null, false),
    ]) {
      final client = _Client();
      var failing = true;
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (request, handler) {
            expect(request.path, '/features');
            failing
                ? handler.reject(DioException(requestOptions: request))
                : handler.resolve(
                    Response(
                      requestOptions: request,
                      statusCode: 200,
                      data: answer,
                    ),
                  );
          },
        ),
      );
      final container = ProviderContainer(
        overrides: [dioClientProvider.overrideWithValue(client)],
      );
      addTearDown(container.dispose);
      container.listen(digitalPurchasesProvider, (_, _) {});
      expect(container.read(digitalPurchasesProvider), isFalse);
      await expectLater(
        container.read(appFeaturesProvider.future),
        throwsA(isA<DioException>()),
      );
      expect(container.read(digitalPurchasesProvider), isFalse);
      failing = false;
      container.invalidate(appFeaturesProvider);
      await container.read(appFeaturesProvider.future);
      expect(container.read(digitalPurchasesProvider), expected);
    }
  });
}
