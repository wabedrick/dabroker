import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'auction.dart';

class AuctionClockNotifier extends StateNotifier<DateTime>
    with WidgetsBindingObserver {
  AuctionClockNotifier() : super(DateTime.now()) {
    WidgetsBinding.instance.addObserver(this);
    if (WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _start();
    }
  }
  Timer? _timer;
  void _start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) state = DateTime.now();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _timer?.cancel();
    if (state == AppLifecycleState.resumed && mounted) {
      this.state = DateTime.now();
      _start();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

final auctionClockProvider =
    StateNotifierProvider.autoDispose<AuctionClockNotifier, DateTime>(
      (ref) => AuctionClockNotifier(),
    );
final auctionMomentProvider = Provider.autoDispose
    .family<AuctionMoment, Auction>(
      (ref, auction) => AuctionMoment(auction, ref.watch(auctionClockProvider)),
    );
final pausedAuctionMomentProvider = Provider.autoDispose
    .family<AuctionMoment, Auction>(
      (ref, auction) => AuctionMoment(auction, DateTime.now()),
    );

/// Only countdowns and bid controls subscribe to this changing presentation.
class AuctionMoment {
  AuctionMoment(Auction auction, DateTime localNow) {
    final now = localNow.add(auction.serverClockOffset);
    ended =
        const {
          'ended',
          'completed',
          'unsold',
          'cancelled',
        }.contains(auction.status) ||
        !auction.endTime.isAfter(now);
    upcoming =
        !ended &&
        auction.startTime.isAfter(now) &&
        const {'scheduled', 'active'}.contains(auction.status);
    live =
        !ended &&
        !upcoming &&
        const {'active', 'scheduled'}.contains(auction.status);
    final remaining = (upcoming ? auction.startTime : auction.endTime)
        .difference(now);
    countdown = remaining <= Duration.zero
        ? 'Time elapsed'
        : '${remaining.inDays > 0 ? '${remaining.inDays}d ' : ''}${remaining.inHours % 24}h ${remaining.inMinutes % 60}m ${remaining.inSeconds % 60}s';
  }
  late final bool ended, upcoming, live;
  late final String countdown;
}

double? parseAuctionBid(String text) {
  final raw = text.trim();
  if (!RegExp(r'^(?:\d+|\d{1,3}(?:,\d{3})+)(?:\.\d{1,2})?$').hasMatch(raw)) {
    return null;
  }
  final value = double.tryParse(raw.replaceAll(',', ''));
  return value != null &&
          value.isFinite &&
          value >= 0 &&
          value <= 9999999999999.99
      ? value
      : null;
}

String? auctionViewerMessage(String? status) => const {
  'leading':
      'You are currently leading. The result is not final until the auction closes.',
  'outbid': 'Your bid has been outbid.',
  'won': 'Your bid was selected. Contact the seller about the next steps.',
  'not_selected': 'The auction completed and your bid was not selected.',
  'unsold': 'The auction ended without a winning bid.',
  'cancelled': 'This auction was cancelled.',
  'closed': 'Bidding has closed. Refresh for the final result.',
}[status];
