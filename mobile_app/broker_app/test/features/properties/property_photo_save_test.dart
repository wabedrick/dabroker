import 'dart:io';

import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/properties/providers/property_management_provider.dart';
import 'package:broker_app/features/properties/repositories/property_api_client.dart';
import 'package:broker_app/features/properties/repositories/property_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements PropertyRepository {}

void main() {
  const oldPhoto = PropertyMedia(
    id: 'old',
    url: 'https://example.test/storage/old.jpg',
  );
  const uploadedPhoto = PropertyMedia(
    id: 'new',
    url: 'https://example.test/storage/new.webp',
  );
  const property = Property(
    id: 'property-1',
    title: 'House',
    status: 'pending',
    gallery: [oldPhoto],
  );
  final file = File('selected-photo.jpg');

  test(
    'create returns the saved upload in its gallery rather than the pre-upload response',
    () async {
      final repository = _Repository();
      when(
        () => repository.createProperty(any()),
      ).thenAnswer((_) async => property.copyWith(gallery: []));
      when(
        () => repository.uploadPropertyMedia(property.id, file),
      ).thenAnswer((_) async => uploadedPhoto);
      final notifier = PropertyManagementNotifier(repository);
      addTearDown(notifier.dispose);
      final saved = await notifier.createProperty(
        {'title': 'House'},
        images: [file],
      );
      expect(saved!.gallery, [uploadedPhoto]);
      expect(saved.status, 'pending');
      expect(notifier.state.hasError, isFalse);
    },
  );

  test(
    'replacement uploads complete before old photos are deleted and the final gallery is returned',
    () async {
      final repository = _Repository();
      final operations = <String>[];
      when(
        () => repository.updateProperty(property.id, any()),
      ).thenAnswer((_) async => property);
      when(() => repository.uploadPropertyMedia(property.id, file)).thenAnswer((
        _,
      ) async {
        operations.add('upload');
        return uploadedPhoto;
      });
      when(() => repository.deletePropertyMedia(property.id, 'old')).thenAnswer(
        (_) async {
          operations.add('delete');
        },
      );
      final notifier = PropertyManagementNotifier(repository);
      addTearDown(notifier.dispose);
      final saved = await notifier.updateProperty(
        property.id,
        {},
        newImages: [file],
        deletedImageIds: ['old'],
      );
      expect(operations, ['upload', 'delete']);
      expect(saved!.gallery, [uploadedPhoto]);
      verifyNever(() => repository.fetchPropertyDetail(property.id));
    },
  );

  test(
    'a failed replacement preserves existing photos and reports failure',
    () async {
      final repository = _Repository();
      when(
        () => repository.updateProperty(property.id, any()),
      ).thenAnswer((_) async => property);
      when(
        () => repository.uploadPropertyMedia(property.id, file),
      ).thenThrow('Photo upload failed.');
      final notifier = PropertyManagementNotifier(repository);
      addTearDown(notifier.dispose);
      final saved = await notifier.updateProperty(
        property.id,
        {},
        newImages: [file],
        deletedImageIds: ['old'],
      );
      expect(saved, isNull);
      expect(notifier.state.error, 'Photo upload failed.');
      verifyNever(() => repository.deletePropertyMedia(property.id, 'old'));
    },
  );

  test(
    'multipart upload preserves the server photo ID and canonical image URL',
    () async {
      final temporary = await Directory.systemTemp.createTemp(
        'dabroker-photo-test-',
      );
      addTearDown(() => temporary.delete(recursive: true));
      final photo = await File(
        '${temporary.path}/cover.png',
      ).writeAsBytes([137, 80, 78, 71]);
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.path, '/owner/properties/property-1/media');
            expect(options.data, isA<FormData>());
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 201,
                data: {
                  'data': {'id': 'new', 'url': uploadedPhoto.url},
                },
              ),
            );
          },
        ),
      );
      final repository = PropertyRepository(PropertyApiClient(dio));
      final saved = await repository.uploadPropertyMedia(property.id, photo);
      expect(saved, uploadedPhoto);
    },
  );
}
