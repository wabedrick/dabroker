import 'dart:async';
import 'dart:convert';

import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/api/policy_prompt.dart';
import 'package:broker_app/core/config/app_config.dart';
import 'package:broker_app/core/config/legal_links.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Server implements HttpClientAdapter {
  bool agreed = false;
  bool alwaysRefuses = false;
  final paths = <String>[];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await requestStream?.drain<void>();
    paths.add(options.path);
    final ok = agreed && !alwaysRefuses;
    return ResponseBody.fromString(
      jsonEncode(ok ? {'data': 'sent'} : {'message': 'Agree first.'}),
      ok ? 201 : 428,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  late _Server server;
  late PolicyPrompt prompt;
  late Dio dio;
  setUp(() {
    server = _Server();
    prompt = PolicyPrompt();
    dio = DioClient(
      baseUrl: 'https://example.invalid/api/v1',
      tokenGetter: () async => 'token',
      onPolicyRequired: prompt.request,
      httpClientAdapter: server,
    ).dio;
  });

  test('a refused post is sent again once the person agrees', () async {
    prompt.handler = () async => server.agreed = true;
    final response = await dio.post<Object?>('/messages', data: {'a': 1});
    expect(response.statusCode, 201);
    expect(server.paths, ['/messages', '/messages']);
  });

  test('a refused photo upload is sent again with its file', () async {
    prompt.handler = () async => server.agreed = true;
    final response = await dio.post<Object?>(
      '/photo',
      data: FormData.fromMap({
        'file': MultipartFile.fromBytes([1, 2, 3], filename: 'a.jpg'),
      }),
    );
    expect(response.statusCode, 201);
  });

  test('declining keeps the refusal and sends nothing again', () async {
    prompt.handler = () async => false;
    await expectLater(
      dio.post<Object?>('/messages'),
      throwsA(
        isA<DioException>().having((e) => e.response?.statusCode, 'code', 428),
      ),
    );
    expect(server.paths, hasLength(1));
  });

  test('a server that keeps refusing is asked only once more', () async {
    var asked = 0;
    server.alwaysRefuses = true;
    prompt.handler = () async {
      asked++;
      return true;
    };
    await expectLater(
      dio.post<Object?>('/messages'),
      throwsA(isA<DioException>()),
    );
    expect(asked, 1);
    expect(server.paths, hasLength(2));
  });

  test('requests refused together share one question', () async {
    var asked = 0;
    final answer = Completer<bool>();
    prompt.handler = () {
      asked++;
      return answer.future;
    };
    final both = Future.wait([
      dio.post<Object?>('/one'),
      dio.post<Object?>('/two'),
    ]);
    // Both must have been refused before the question is answered.
    while (server.paths.length < 2) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
    server.agreed = true;
    answer.complete(true);
    await both;
    expect(asked, 1);
    expect(server.paths, hasLength(4));
  });

  test('policy pages are on the website when it has its own address', () async {
    addTearDown(AppConfig.resetForTest);
    await AppConfig.load(
      environmentOverride: 'production',
      apiBaseUrlOverride: 'https://api.example.invalid/api/v1',
      webBaseUrlOverride: 'https://example.invalid/',
    );
    expect(
      '${LegalPage.privacy.uri}',
      'https://example.invalid/privacy-policy',
    );
    await expectLater(
      AppConfig.load(
        environmentOverride: 'production',
        apiBaseUrlOverride: 'https://api.example.invalid/api/v1',
        webBaseUrlOverride: 'http://example.invalid',
      ),
      throwsStateError,
    );
  });

  test('policy pages are on the API host', () {
    addTearDown(AppConfig.resetForTest);
    AppConfig.setForTest(
      AppConfig(apiBaseUrl: 'https://example.invalid/api/v1'),
    );
    expect(
      [for (final page in LegalPage.values) '${page.uri}'],
      [
        'https://example.invalid/terms-and-conditions',
        'https://example.invalid/community-guidelines',
        'https://example.invalid/privacy-policy',
        'https://example.invalid/refund-policy',
        'https://example.invalid/support',
      ],
    );
  });
}
