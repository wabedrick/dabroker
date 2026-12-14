import 'package:broker_app/features/saved_listings/models/saved_listing.dart';
import 'package:broker_app/features/saved_listings/repositories/dio_saved_listings_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Dio dio;
  late DioSavedListingsRepository repository;
  final requests = <RequestOptions>[];
  Object? payload;
  setUp(() {
    requests.clear();
    dio = Dio();
    repository = DioSavedListingsRepository(dio);
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requests.add(options);
          handler.resolve(
            Response(requestOptions: options, data: payload, statusCode: 200),
          );
        },
      ),
    );
    addTearDown(() => dio.close(force: true));
  });
  for (final kind in ['properties', 'lodgings']) {
    test('$kind responses become typed, immutable saved entries', () async {
      payload = {
        'data': [
          {'id': 14, 'title': 'A saved listing'},
        ],
        'meta': {'last_page': '3'},
      };
      final page = await repository.fetchPage(kind: kind, page: 2);
      expect(page.lastPage, 3);
      expect(page.items.single.id, '14');
      expect(
        page.items.single,
        kind == 'properties' ? isA<SavedProperty>() : isA<SavedLodging>(),
      );
      expect(() => page.items.clear(), throwsUnsupportedError);
      expect(requests.single.path, '/favorites/$kind');
      expect(requests.single.queryParameters, {'page': 2});
    });
  }
  for (final invalid in [
    null,
    {'data': {}},
    {
      'data': [false],
    },
    {
      'data': [],
      'meta': {'last_page': 0},
    },
  ]) {
    test(
      'malformed saved response $invalid is an error rather than an empty page',
      () async {
        payload = invalid;
        await expectLater(
          repository.fetchPage(kind: 'properties', page: 1),
          throwsFormatException,
        );
      },
    );
  }
  test(
    'save and remove keep the existing endpoint and method contract',
    () async {
      payload = {};
      await repository.setSaved((kind: 'lodgings', id: 'stay'), saved: true);
      await repository.setSaved((kind: 'lodgings', id: 'stay'), saved: false);
      expect(requests.map((request) => request.path), [
        '/favorites/lodgings/stay',
        '/favorites/lodgings/stay',
      ]);
      expect(requests.map((request) => request.method), ['POST', 'DELETE']);
    },
  );
  test(
    'unsupported listing types cannot create arbitrary favorite requests',
    () async {
      await expectLater(
        repository.fetchPage(kind: '../admin', page: 1),
        throwsArgumentError,
      );
      expect(requests, isEmpty);
    },
  );
}
