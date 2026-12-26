import assert from 'node:assert/strict';
import test from 'node:test';
import { auctionState, minimumAuctionBid, needsIdentityToBid } from '../src/lib/auctionState.ts';
const now = Date.parse('2026-12-11T12:00:00Z');
const auction = { id: 1, public_id: 'auction-1', status: 'active', currency: 'UGX', starting_price: '100000.00', start_time: '2026-12-11T11:00:00Z', end_time: '2026-12-11T13:00:00Z' };
test('auction state distinguishes upcoming, live and terminal outcomes', () => {
  assert.equal(auctionState(auction, now), 'live');
  assert.equal(auctionState({ ...auction, status: 'scheduled', start_time: '2026-12-11T12:30:00Z' }, now), 'upcoming');
  for (const status of ['completed', 'unsold', 'cancelled']) assert.equal(auctionState({ ...auction, status }, now), 'ended');
  assert.equal(auctionState(auction, now + 3600000), 'ended');
  assert.equal(auctionState({ ...auction, end_time: 'invalid' }, now), 'ended');
});
test('only a known unverified viewer is sent to verify before bidding', () => {
  assert.equal(needsIdentityToBid({ ...auction, viewer_identity_verified: false }), true);
  assert.equal(needsIdentityToBid({ ...auction, viewer_identity_verified: true }), false);
  assert.equal(needsIdentityToBid(auction), false);
});
test('minimum bids use server policy and currency-specific fallback', () => {
  assert.equal(minimumAuctionBid({ ...auction, minimum_next_bid: '102000.50' }), 102000.50);
  assert.equal(minimumAuctionBid(auction), 101000);
  assert.equal(minimumAuctionBid({ ...auction, currency: 'USD' }), 100001);
});
