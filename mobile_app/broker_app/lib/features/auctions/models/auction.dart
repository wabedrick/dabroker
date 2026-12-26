import '../../../data/models/property.dart';

class BidUser {
  final int id;
  final String name;

  const BidUser({required this.id, required this.name});

  factory BidUser.fromJson(Map<String, dynamic> json) {
    return BidUser(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      name: json['name']?.toString() ?? 'Bidder',
    );
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}

class Bid {
  final int id;
  final String publicId;
  final int auctionId;
  final int userId;
  final double amount;
  final DateTime createdAt;
  final BidUser? user;

  const Bid({
    required this.id,
    required this.publicId,
    required this.auctionId,
    required this.userId,
    required this.amount,
    required this.createdAt,
    this.user,
  });

  factory Bid.fromJson(Map<String, dynamic> json) {
    return Bid(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      publicId: json['public_id']?.toString() ?? json['id']?.toString() ?? '',
      auctionId: json['auction_id'] is int
          ? json['auction_id'] as int
          : int.tryParse(json['auction_id']?.toString() ?? '0') ?? 0,
      userId: json['user_id'] is int
          ? json['user_id'] as int
          : int.tryParse(json['user_id']?.toString() ?? '0') ?? 0,
      amount: (json['amount'] is num)
          ? (json['amount'] as num).toDouble()
          : double.tryParse(json['amount']?.toString() ?? '0') ?? 0.0,
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      user: json['user'] != null && json['user'] is Map<String, dynamic>
          ? BidUser.fromJson(json['user'] as Map<String, dynamic>)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'public_id': publicId,
    'auction_id': auctionId,
    'user_id': userId,
    'amount': amount,
    'created_at': createdAt.toIso8601String(),
    if (user != null) 'user': user!.toJson(),
  };
}

class Auction {
  final int id;
  final String publicId;
  final int propertyId;
  final int sellerId;
  final DateTime startTime;
  final DateTime endTime;
  final double startingPrice;
  final double? reservePrice;
  final double? currentPrice;
  final String status;
  final int? winningBidId;
  final Property? property;
  final Bid? highestBid;
  final List<Bid> bids;
  final DateTime createdAt;
  final int? bidCount;
  final double? serverMinimumNextBid;
  final double? serverBidIncrement;
  final String? auctionCurrency;
  final Duration serverClockOffset;
  final String? viewerBidStatus;

  /// Whether the signed-in person's identity is approved, which bidding needs.
  /// Null when signed out or when the server did not say; it still decides.
  final bool? viewerIdentityVerified;

  const Auction({
    required this.id,
    required this.publicId,
    required this.propertyId,
    required this.sellerId,
    required this.startTime,
    required this.endTime,
    required this.startingPrice,
    this.reservePrice,
    this.currentPrice,
    required this.status,
    this.winningBidId,
    this.property,
    this.highestBid,
    this.bids = const [],
    required this.createdAt,
    this.bidCount,
    this.serverMinimumNextBid,
    this.serverBidIncrement,
    this.auctionCurrency,
    this.serverClockOffset = Duration.zero,
    this.viewerBidStatus,
    this.viewerIdentityVerified,
  });

  bool get needsIdentityToBid => viewerIdentityVerified == false;
  DateTime get serverNow => DateTime.now().add(serverClockOffset);
  int get totalBids => bidCount ?? bids.length;
  double get bidIncrement =>
      serverBidIncrement ?? (currency.toUpperCase() == 'UGX' ? 1000 : 1);

  bool get isEnded =>
      const {'ended', 'completed', 'unsold', 'cancelled'}.contains(status) ||
      !endTime.isAfter(serverNow);
  bool get isUpcoming =>
      !isEnded &&
      startTime.isAfter(serverNow) &&
      const {'scheduled', 'active'}.contains(status);
  bool get isLive =>
      !isEnded && !isUpcoming && const {'active', 'scheduled'}.contains(status);
  Duration get timeRemaining {
    final remaining = (isUpcoming ? startTime : endTime).difference(serverNow);
    return remaining.isNegative ? Duration.zero : remaining;
  }

  double get currentEffectivePrice {
    var value = startingPrice;
    for (final price in [currentPrice, highestBid?.amount]) {
      if (price != null && price > value) value = price;
    }
    return value;
  }

  double get minimumNextBid =>
      serverMinimumNextBid ??
      ((currentEffectivePrice * 100).round() + (bidIncrement * 100).round()) /
          100;
  String get currency => auctionCurrency ?? property?.currency ?? 'UGX';

  factory Auction.fromJson(Map<String, dynamic> json) {
    Property? prop;
    if (json['property'] != null && json['property'] is Map<String, dynamic>) {
      try {
        prop = Property.fromJson(json['property'] as Map<String, dynamic>);
      } catch (_) {
        prop = null;
      }
    }

    Bid? highBid;
    if (json['highest_bid'] != null &&
        json['highest_bid'] is Map<String, dynamic>) {
      try {
        highBid = Bid.fromJson(json['highest_bid'] as Map<String, dynamic>);
      } catch (_) {
        highBid = null;
      }
    }

    final rawBids = json['bids'];
    final parsedBids = <Bid>[];
    if (rawBids is List) {
      for (final item in rawBids) {
        if (item is Map<String, dynamic>) {
          try {
            parsedBids.add(Bid.fromJson(item));
          } catch (_) {}
        }
      }
      // Sort bids descending by amount
      parsedBids.sort((a, b) => b.amount.compareTo(a.amount));
    }

    return Auction(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      publicId: json['public_id']?.toString() ?? json['id']?.toString() ?? '',
      propertyId: json['property_id'] is int
          ? json['property_id'] as int
          : int.tryParse(json['property_id']?.toString() ?? '0') ?? 0,
      sellerId: json['seller_id'] is int
          ? json['seller_id'] as int
          : int.tryParse(json['seller_id']?.toString() ?? '0') ?? 0,
      startTime: DateTime.parse(json['start_time'].toString()).toLocal(),
      endTime: DateTime.parse(json['end_time'].toString()).toLocal(),
      startingPrice: (json['starting_price'] is num)
          ? (json['starting_price'] as num).toDouble()
          : double.tryParse(json['starting_price']?.toString() ?? '0') ?? 0.0,
      reservePrice: json['reserve_price'] != null
          ? (json['reserve_price'] is num
                ? (json['reserve_price'] as num).toDouble()
                : double.tryParse(json['reserve_price'].toString()))
          : null,
      currentPrice: json['current_price'] != null
          ? (json['current_price'] is num
                ? (json['current_price'] as num).toDouble()
                : double.tryParse(json['current_price'].toString()))
          : null,
      status: json['status']?.toString() ?? 'active',
      winningBidId: json['winning_bid_id'] is int
          ? json['winning_bid_id'] as int
          : int.tryParse(json['winning_bid_id']?.toString() ?? ''),
      property: prop,
      highestBid: highBid,
      bids: parsedBids,
      bidCount: int.tryParse('${json['bid_count']}'),
      serverMinimumNextBid: double.tryParse('${json['minimum_next_bid']}'),
      serverBidIncrement: double.tryParse('${json['bid_increment']}'),
      auctionCurrency: json['currency']?.toString(),
      viewerBidStatus: json['viewer_bid_status'] as String?,
      viewerIdentityVerified: json['viewer_identity_verified'] as bool?,
      serverClockOffset:
          DateTime.tryParse(
            '${json['server_time']}',
          )?.difference(DateTime.now()) ??
          Duration.zero,
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
    );
  }
}
