import 'package:broker_app/core/errors/request_failure.dart';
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

  Future<List<Auction>> getAuctions({int page = 1}) async =>
      (await getAuctionPage(page: page)).items;

  Future<AuctionPage> getAuctionPage({
    int page = 1,
    String status = 'all',
    String? propertyId,
  }) async {
    try {
      final response = await _dio.get(
        '/auctions',
        queryParameters: {
          'page': page,
          'status': status,
          if (propertyId != null) 'property': propertyId,
        },
      );
      final raw = response.data;
      final map = raw is Map ? Map<String, dynamic>.from(raw) : null;
      final data = raw is List ? raw : map?['data'];
      if (data is! List) {
        throw const FormatException('Invalid auction list response');
      }
      final meta = map?['meta'] is Map ? map!['meta'] as Map : map;
      return AuctionPage(
        items: data
            .map(
              (item) =>
                  Auction.fromJson(Map<String, dynamic>.from(item as Map)),
            )
            .toList(),
        page: (meta?['current_page'] as num?)?.toInt() ?? page,
        lastPage: (meta?['last_page'] as num?)?.toInt() ?? page,
      );
    } catch (e) {
      throw RequestFailure.from(e);
    }
  }

  Future<Auction> createAuction(Map<String, dynamic> data) async {
    try {
      final response = await _dio.post('/auctions', data: data);
      return Auction.fromJson(
        Map<String, dynamic>.from(
          response.data['data'] is Map ? response.data['data'] : response.data,
        ),
      );
    } catch (e) {
      throw RequestFailure.from(e);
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
        throw const FormatException('Invalid auction response format');
      }
      return Auction.fromJson(data);
    } catch (e) {
      throw RequestFailure.from(e);
    }
  }

  Future<Bid> placeBid(String publicId, double amount) async {
    try {
      final response = await _dio.post(
        '/auctions/$publicId/bid',
        data: {'amount': amount.toStringAsFixed(2)},
      );
      final raw = response.data;
      final Map<String, dynamic> data;
      if (raw is Map<String, dynamic> && raw['data'] is Map<String, dynamic>) {
        data = raw['data'] as Map<String, dynamic>;
      } else if (raw is Map<String, dynamic>) {
        data = raw;
      } else {
        throw const FormatException('Invalid bid response format');
      }
      return Bid.fromJson(data);
    } on DioException catch (e) {
      final data = e.response?.data;
      final minimum = data is Map
          ? double.tryParse('${data['minimum_next_bid']}')
          : null;
      throw AuctionBidRejected(
        ApiErrorHandler.getErrorMessage(e),
        minimum,
        uncertain: e.response == null || (e.response?.statusCode ?? 0) >= 500,
      );
    } catch (e) {
      throw RequestFailure.from(e);
    }
  }
}

class AuctionPage {
  const AuctionPage({
    required this.items,
    required this.page,
    required this.lastPage,
  });
  final List<Auction> items;
  final int page, lastPage;
}

class AuctionBidRejected implements Exception {
  const AuctionBidRejected(
    this.message,
    this.minimum, {
    this.uncertain = false,
  });
  final String message;
  final double? minimum;
  final bool uncertain;
  @override
  String toString() => message;
}
