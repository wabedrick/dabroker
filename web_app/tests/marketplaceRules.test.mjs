import assert from 'node:assert/strict';
import test from 'node:test';
import { auctionRequest, scheduleProblem, timeLeft } from '../src/lib/auctionSchedule.ts';
import { notificationPath } from '../src/lib/notificationTarget.ts';
import { payoutNumberProblem } from '../src/lib/payoutAccount.ts';
import { returnPath, signInPath } from '../src/lib/returnPath.ts';

test('signing in only ever returns to a page on this site', () => {
  assert.equal(returnPath('/lodgings/a?from=2027-01-02'), '/lodgings/a?from=2027-01-02');
  for (const bad of [null, '', 'https://evil.test', '//evil.test', '/\\evil.test', '/a\\b', '/\n/evil.test', '/auth/login', 'javascript:alert(1)']) {
    assert.equal(returnPath(bad), '/', String(bad));
  }
  assert.equal(signInPath('/bookings?x=1'), '/auth/login?from=%2Fbookings%3Fx%3D1');
  assert.equal(signInPath(), '/auth/login');
});

test('an auction needs valid amounts and a future bidding window', () => {
  const now = new Date('2027-01-02T10:00:00Z');
  const ready = { start: new Date('2027-01-02T11:00:00Z'), end: new Date('2027-01-03T11:00:00Z'), startingPrice: '100.50', reservePrice: '' };
  assert.equal(scheduleProblem(ready, now), null);
  for (const change of [{ startingPrice: '1.234' }, { startingPrice: '' }, { reservePrice: '99' }, { reservePrice: 'x' }, { start: now }, { end: ready.start }, { start: new Date('') }]) {
    assert.ok(scheduleProblem({ ...ready, ...change }, now), JSON.stringify(change));
  }
  assert.deepEqual(auctionRequest('p1', ready), { property_id: 'p1', start_time: '2027-01-02T11:00:00.000Z', end_time: '2027-01-03T11:00:00.000Z', starting_price: '100.50' });
  assert.equal(auctionRequest('p1', { ...ready, reservePrice: '200' }).reserve_price, '200');
});

test('time left is short and never negative', () => {
  const now = Date.parse('2027-01-02T10:00:00Z');
  assert.equal(timeLeft('2027-01-04T14:00:00Z', now), '2d 4h');
  assert.equal(timeLeft('2027-01-02T13:12:00Z', now), '3h 12m');
  assert.equal(timeLeft('2027-01-02T10:05:09Z', now), '5m 9s');
  assert.equal(timeLeft('2027-01-01T10:00:00Z', now), '0m 0s');
  assert.equal(timeLeft(undefined, now), '0m 0s');
});

test('payout numbers follow the server rules', () => {
  assert.equal(payoutNumberProblem('mobile_money', '+256 700-000 000'), null);
  assert.ok(payoutNumberProblem('mobile_money', '12345'));
  assert.equal(payoutNumberProblem('bank', '9030 0012 34AB'), null);
  assert.ok(payoutNumberProblem('bank', 'AB#1234'));
});

test('notifications open the matching page', () => {
  assert.equal(notificationPath({ kind: 'booking', id: 'b/1' }), '/bookings/b%2F1');
  assert.equal(notificationPath({ kind: 'organization', id: 'x' }), '/organizations');
  assert.equal(notificationPath({ kind: 'subscription', id: 'x' }), null);
  assert.equal(notificationPath({ kind: 'booking', id: '' }), null);
  assert.equal(notificationPath(null), null);
});
