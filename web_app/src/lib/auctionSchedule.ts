export interface AuctionSchedule { start: Date; end: Date; startingPrice: string; reservePrice: string }

/** At most two decimal places, within what the server stores. */
const isAmount = (text: string) => /^\d+(\.\d{1,2})?$/.test(text) && Number(text) <= 9999999999999.99;

/** What still stops this auction from being scheduled, or null when it is ready. */
export function scheduleProblem({ start, end, startingPrice, reservePrice }: AuctionSchedule, now: Date): string | null {
  if (!isAmount(startingPrice)) return 'Enter a starting price with at most two decimal places.';
  if (reservePrice && !isAmount(reservePrice)) return 'Enter a reserve with at most two decimal places.';
  if (reservePrice && Number(reservePrice) < Number(startingPrice)) return 'The reserve must be at least the starting price.';
  if (!(start > now) || !(end > start)) return 'Choose a future start and a later closing time.';
  return null;
}

export const auctionRequest = (propertyId: string, { start, end, startingPrice, reservePrice }: AuctionSchedule) => ({
  property_id: propertyId,
  start_time: start.toISOString(),
  end_time: end.toISOString(),
  starting_price: startingPrice,
  ...(reservePrice ? { reserve_price: reservePrice } : {}),
});

/** "2d 4h", "3h 12m" or "5m 9s". */
export function timeLeft(until: string | undefined, now: number): string {
  const seconds = Math.max(0, Math.floor((Date.parse(until ?? '') - now) / 1000)) || 0;
  const days = Math.floor(seconds / 86400), hours = Math.floor(seconds / 3600) % 24, minutes = Math.floor(seconds / 60) % 60;
  if (days) return `${days}d ${hours}h`;
  if (hours) return `${hours}h ${minutes}m`;
  return `${minutes}m ${seconds % 60}s`;
}
