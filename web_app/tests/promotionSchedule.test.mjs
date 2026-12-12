import test from 'node:test';
import assert from 'node:assert/strict';
import { latestBoostStart, validateBoostStart } from '../src/features/properties/promotionSchedule.ts';

const period = { duration_days: 1, resets_at: '2027-01-01T00:00:00Z', subscription_ends_at: '2026-12-22T12:00:00Z' };
const now = Date.parse('2026-12-12T09:00:00Z');

test('a whole boost must fit within the subscription and UTC allowance month', () => {
  assert.equal(latestBoostStart(period).toISOString(), '2026-12-21T12:00:00.000Z');
  assert.equal(validateBoostStart('2026-12-21T12:00:00Z', period, now), undefined);
  assert.ok(validateBoostStart('2026-12-21T12:01:00Z', period, now));
  const laterExpiry = { ...period, subscription_ends_at: '2027-02-01T00:00:00Z' };
  assert.ok(validateBoostStart('2027-01-01T00:00:00Z', laterExpiry, now));
  assert.equal(validateBoostStart('2026-12-31T23:59:00Z', laterExpiry, now), undefined);
});

test('start now remains available but invalid or past scheduled times are rejected', () => {
  assert.equal(validateBoostStart('', period, now), undefined);
  assert.ok(validateBoostStart('not-a-date', period, now));
  assert.ok(validateBoostStart('2026-12-11T09:00:00Z', period, now));
});
