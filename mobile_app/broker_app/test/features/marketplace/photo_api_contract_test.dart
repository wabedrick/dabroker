import 'dart:io';
import 'package:broker_app/features/properties/repositories/property_api_client.dart';
import 'package:broker_app/features/properties/repositories/property_repository.dart';
import 'package:broker_app/features/lodgings/repositories/lodging_api_client.dart';
import 'package:broker_app/features/lodgings/repositories/lodging_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final property in [false, true]) {
    test(
      '${property ? 'property' : 'lodging'} upload carries its retry key and progress callback',
      () async {
        final temporary = await Directory.systemTemp.createTemp(
          'dabroker-upload-contract-',
        );
        addTearDown(() => temporary.delete(recursive: true));
        final file = await File(
          '${temporary.path}/photo.jpg',
        ).writeAsBytes([1, 2, 3]);
        final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
        addTearDown(() => dio.close(force: true));
        var progressed = false;
        dio.interceptors.add(
          InterceptorsWrapper(
            onRequest: (request, handler) {
              expect(
                request.path,
                property
                    ? '/owner/properties/id/media'
                    : '/host/lodgings/id/media',
              );
              final form = request.data as FormData;
              expect(
                form.fields.map((e) => '${e.key}=${e.value}'),
                contains('upload_id=stable-key'),
              );
              expect(form.files.single.key, 'file');
              request.onSendProgress!(3, 3);
              handler.resolve(
                Response(
                  requestOptions: request,
                  statusCode: 201,
                  data: {
                    'data': {
                      'id': 'photo-id',
                      'url': 'https://example.test/photo.webp',
                    },
                  },
                ),
              );
            },
          ),
        );
        if (property) {
          final photo = await PropertyRepository(PropertyApiClient(dio))
              .uploadPropertyMedia(
                'id',
                file,
                uploadId: 'stable-key',
                onSendProgress: (_, __) => progressed = true,
              );
          expect(photo.id, 'photo-id');
        } else {
          final photo = await LodgingRepository(LodgingApiClient(dio))
              .uploadLodgingMedia(
                'id',
                file,
                uploadId: 'stable-key',
                onSendProgress: (_, __) => progressed = true,
              );
          expect(photo.id, 'photo-id');
        }
        expect(progressed, isTrue);
      },
    );
  }
}
