import type { Auction } from '../types/index';

export function auctionState(auction: Auction, now = Date.now()): 'live' | 'upcoming' | 'ended' {
  if (['ended', 'completed', 'unsold', 'cancelled'].includes(auction.status ?? '')) return 'ended';
  const end = Date.parse(auction.end_time ?? '');
  const start = Date.parse(auction.start_time ?? '');
  if (!Number.isFinite(end) || end <= now) return 'ended';
  if (start > now && ['scheduled', 'active'].includes(auction.status ?? '')) return 'upcoming';
  return Number.isFinite(start) && ['active', 'scheduled'].includes(auction.status ?? '') ? 'live' : 'ended';
}

export function minimumAuctionBid(auction: Auction): number {
  const supplied = Number(auction.minimum_next_bid);
  if (auction.minimum_next_bid != null && Number.isFinite(supplied)) return supplied;
  const price = Math.max(Number(auction.starting_price), Number(auction.current_price ?? 0));
  const increment = Number(auction.bid_increment ?? ((auction.currency ?? 'UGX').toUpperCase() === 'UGX' ? 1000 : 1));
  return price + increment;
}
