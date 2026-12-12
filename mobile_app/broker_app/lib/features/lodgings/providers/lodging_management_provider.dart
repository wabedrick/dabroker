import 'package:broker_app/core/models/listing_photo_draft.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_app/features/lodgings/providers/lodging_list_provider.dart';
import 'package:broker_app/features/lodgings/repositories/lodging_repository.dart';

final lodgingManagementProvider =
    StateNotifierProvider<LodgingManagementNotifier, AsyncValue<void>>((ref) {
      final repository = ref.watch(lodgingRepositoryProvider);
      return LodgingManagementNotifier(repository);
    });

class LodgingManagementNotifier extends StateNotifier<AsyncValue<void>> {
  LodgingManagementNotifier(this._repository)
    : super(const AsyncValue.data(null));

  final LodgingRepository _repository;

  Future<bool> createLodging(
    Map<String, dynamic> data, {
    List<File>? images,
    ListingPhotoDraft? photoDraft,
  }) async {
    state = const AsyncValue.loading();
    try {
      if (photoDraft != null) return await _saveDraft(photoDraft, data);
      final lodging = await _repository.createLodging(data);

      if (images != null && images.isNotEmpty) {
        for (final image in images) {
          await _repository.uploadLodgingMedia(lodging.id, image);
        }
      }

      state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> updateLodging(
    String id,
    Map<String, dynamic> data, {
    List<File>? newImages,
    List<String>? deletedImageIds,
    ListingPhotoDraft? photoDraft,
  }) async {
    state = const AsyncValue.loading();
    try {
      if (photoDraft != null) return await _saveDraft(photoDraft, data);
      await _repository.updateLodging(id, data);

      if (newImages != null && newImages.isNotEmpty) {
        for (final image in newImages) {
          await _repository.uploadLodgingMedia(id, image);
        }
      }

      if (deletedImageIds != null && deletedImageIds.isNotEmpty) {
        for (final mediaId in deletedImageIds) {
          await _repository.deleteLodgingMedia(id, mediaId);
        }
      }

      state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> createLodgingRoom(
    String lodgingId,
    Map<String, dynamic> data, {
    List<File>? images,
  }) async {
    state = const AsyncValue.loading();
    try {
      final room = await _repository.createLodgingRoom(lodgingId, data);

      if (images != null && images.isNotEmpty) {
        for (final image in images) {
          await _repository.uploadLodgingRoomMedia(
            lodgingId,
            room['id'].toString(),
            image,
          );
        }
      }

      state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> updateLodgingRoom(
    String lodgingId,
    String roomId,
    Map<String, dynamic> data, {
    List<File>? newImages,
  }) async {
    state = const AsyncValue.loading();
    try {
      await _repository.updateLodgingRoom(lodgingId, roomId, data);

      if (newImages != null && newImages.isNotEmpty) {
        for (final image in newImages) {
          await _repository.uploadLodgingRoomMedia(lodgingId, roomId, image);
        }
      }

      state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> deleteLodgingRoom(String lodgingId, String roomId) async {
    state = const AsyncValue.loading();
    try {
      await _repository.deleteLodgingRoom(lodgingId, roomId);
      state = const AsyncValue.data(null);
      return true;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      return false;
    }
  }

  Future<bool> _saveDraft(
    ListingPhotoDraft draft,
    Map<String, dynamic> data,
  ) async {
    await draft.save<Lodging>(
      create: (key) =>
          _repository.createLodging({...data, 'client_request_id': key}),
      update: (id) => _repository.updateLodging(id, data),
      idOf: (l) => l.id,
      upload: (id, file, token, progress) async {
        final photo = await _repository.uploadLodgingMedia(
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
        return PhotoReceipt(photo.id!, photo.url, thumbnail: photo.thumbUrl);
      },
      delete: _repository.deleteLodgingMedia,
      order: _repository.orderLodgingMedia,
    );
    if (mounted) state = const AsyncValue.data(null);
    return true;
  }
}
