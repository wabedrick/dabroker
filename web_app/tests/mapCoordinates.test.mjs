import assert from 'node:assert/strict';
import test from 'node:test';
import { validMapCoordinates, mapDirections, mapPoint } from '../src/lib/mapCoordinates.ts';

test('maps display zero coordinates and reject missing, invalid and impossible positions', () => {
  assert.equal(validMapCoordinates(0, 0), true);
  assert.equal(validMapCoordinates(0, 32.5), true);
  assert.equal(validMapCoordinates(-90, -180), true);
  assert.deepEqual(mapPoint('0.3000000', '32.5000000'), { lat: .3, lng: 32.5 });
  assert.equal(validMapCoordinates('0', '32'), true);
  for (const [lat, lng] of [[null, 0], [undefined, 32], [NaN, 32], [Infinity, 32], [91, 32], [0, 181], ['garbage', 32], ['', 32], [' ', 32]]) {
    assert.equal(validMapCoordinates(lat, lng), false);
  }
});
test('directions retain the selected coordinate and use the external map API contract', () => {
  const url = new URL(mapDirections(0, 32.5));
  assert.equal(url.origin, 'https://www.google.com');
  assert.equal(url.searchParams.get('api'), '1');
  assert.equal(url.searchParams.get('destination'), '0,32.5');
});
