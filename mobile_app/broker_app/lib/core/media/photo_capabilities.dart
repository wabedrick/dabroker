import 'package:broker_app/core/providers/app_providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the server supports for listing photos.
abstract interface class PhotoCapabilityRepository {
  /// Whether photos can be reordered. Unknown or unreachable means no.
  Future<bool> supportsOrdering();
}

class DioPhotoCapabilityRepository implements PhotoCapabilityRepository {
  DioPhotoCapabilityRepository(this._dio);
  final Dio _dio;

  @override
  Future<bool> supportsOrdering() async {
    try {
      final response = await _dio
          .get<Object?>('/photo-capabilities')
          .timeout(const Duration(seconds: 5));
      final body = response.data;
      return body is Map && body['ordering'] == true;
    } catch (_) {
      // Ordering is optional: editing works without it.
      return false;
    }
  }
}

final photoCapabilityRepositoryProvider = Provider<PhotoCapabilityRepository>(
  (ref) => DioPhotoCapabilityRepository(ref.watch(dioClientProvider).dio),
);

final photoOrderingProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(photoCapabilityRepositoryProvider).supportsOrdering(),
);
