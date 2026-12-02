import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/utils/api_error_handler.dart';
import '../models/auction.dart';

final auctionRepositoryProvider = Provider<AuctionRepository>((ref) {
  final dioClient = ref.watch(dioClientProvider);
  return AuctionRepository(dioClient.dio);
});

class AuctionRepository {
  final Dio _dio;

  AuctionRepository(this._dio);

  Future<List<Auction>> getAuctions({int page = 1}) async {
    try {
      final response = await _dio.get('/auctions', queryParameters: {'page': page});
      final raw = response.data;
      final List items;
      if (raw is Map<String, dynamic> && raw['data'] is List) {
        items = raw['data'] as List;
      } else if (raw is List) {
        items = raw;
      } else {
        items = const [];
      }

      return items
          .whereType<Map<String, dynamic>>()
          .map((json) => Auction.fromJson(json))
          .toList();
    } catch (e) {
      throw ApiErrorHandler.getErrorMessage(e);
    }
  }

  Future<Auction> getAuctionDetail(String publicId) async {
    try {
      final response = await _dio.get('/auctions/$publicId');
      final raw = response.data;
      final Map<String, dynamic> data;
      if (raw is Map<String, dynamic> && raw['data'] is Map<String, dynamic>) {
        data = raw['data'] as Map<String, dynamic>;
      } else if (raw is Map<String, dynamic>) {
        data = raw;
      } else {
        throw 'Invalid auction response format';
      }
      return Auction.fromJson(data);
    } catch (e) {
      throw ApiErrorHandler.getErrorMessage(e);
    }
  }

  Future<Bid> placeBid(String publicId, double amount) async {
    try {
      final response = await _dio.post(
        '/auctions/$publicId/bid',
        data: {'amount': amount},
      );
      final raw = response.data;
      final Map<String, dynamic> data;
      if (raw is Map<String, dynamic> && raw['data'] is Map<String, dynamic>) {
        data = raw['data'] as Map<String, dynamic>;
      } else if (raw is Map<String, dynamic>) {
        data = raw;
      } else {
        throw 'Invalid bid response format';
      }
      return Bid.fromJson(data);
    } catch (e) {
      throw ApiErrorHandler.getErrorMessage(e);
    }
  }
}
