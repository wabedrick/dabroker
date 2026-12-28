import assert from 'node:assert/strict';
import test from 'node:test';
import { listerRole } from '../src/features/properties/listerRole.ts';

test('a listing for sale has a seller and one for rent has a host', () => {
  assert.equal(listerRole('sale'), 'Seller');
  assert.equal(listerRole('rent'), 'Host');
  assert.equal(listerRole(undefined), null);
});
