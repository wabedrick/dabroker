import 'package:broker_app/core/models/listing_photo_draft.dart';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:broker_app/features/properties/repositories/property_repository.dart';

final propertyManagementProvider =
    StateNotifierProvider<PropertyManagementNotifier, AsyncValue<void>>((ref) {
      final repository = ref.watch(propertyRepositoryProvider);
      return PropertyManagementNotifier(repository);
    });

class PropertyManagementNotifier extends StateNotifier<AsyncValue<void>> {
  PropertyManagementNotifier(this._repository)
    : super(const AsyncValue.data(null));

  final PropertyRepository _repository;

  Future<Property?> createProperty(
    Map<String, dynamic> data, {
    List<File>? images,
    ListingPhotoDraft? photoDraft,
  }) async {
    state = const AsyncValue.loading();
    try {
      if (photoDraft != null) return await _saveDraft(photoDraft, data);
      final property = await _repository.createProperty(data);
      final gallery = [...?property.gallery];

      if (images != null && images.isNotEmpty) {
        for (final image in images) {
          gallery.add(
            await _repository.uploadPropertyMedia(property.id, image),
          );
        }
      }

      state = const AsyncValue.data(null);
      return property.copyWith(gallery: gallery);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return null;
    }
  }

  Future<Property?> updateProperty(
    String id,
    Map<String, dynamic> data, {
    List<File>? newImages,
    List<String>? deletedImageIds,
    ListingPhotoDraft? photoDraft,
  }) async {
    state = const AsyncValue.loading();
    try {
      if (photoDraft != null) return await _saveDraft(photoDraft, data);
      final property = await _repository.updateProperty(id, data);
      final gallery = [...?property.gallery];

      if (newImages != null && newImages.isNotEmpty) {
        for (final image in newImages) {
          gallery.add(await _repository.uploadPropertyMedia(id, image));
        }
      }

      // Keep existing photos until every replacement has uploaded successfully.
      if (deletedImageIds != null && deletedImageIds.isNotEmpty) {
        for (final mediaId in deletedImageIds) {
          await _repository.deletePropertyMedia(id, mediaId);
          gallery.removeWhere((media) => media.id == mediaId);
        }
      }

      state = const AsyncValue.data(null);
      return property.copyWith(gallery: gallery);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return null;
    }
  }

  Future<Property> _saveDraft(
    ListingPhotoDraft draft,
    Map<String, dynamic> data,
  ) async {
    final property = await draft.save<Property>(
      create: (key) =>
          _repository.createProperty({...data, 'client_request_id': key}),
      update: (id) => _repository.updateProperty(id, data),
      idOf: (p) => p.id,
      upload: (id, file, token, progress) async {
        final photo = await _repository.uploadPropertyMedia(
          id,
          file,
          uploadId: token,
          onSendProgress: progress,
        );
        if (photo.id == null) {
          throw StateError(
            'The server did not confirm this photo. Please retry.',
          );
        }
        return PhotoReceipt(
          photo.id!,
          photo.url ?? '',
          thumbnail: photo.thumbnailUrl,
        );
      },
      delete: _repository.deletePropertyMedia,
      order: _repository.orderPropertyMedia,
    );
    if (mounted) state = const AsyncValue.data(null);
    return property.copyWith(
      gallery: [
        for (final p in draft.items)
          PropertyMedia(id: p.mediaId, url: p.url, thumbnailUrl: p.thumbnail),
      ],
    );
  }
}
