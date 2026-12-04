import assert from 'node:assert/strict';
import test from 'node:test';
import { propertyQuery } from '../src/api/propertyQuery.ts';

test('organic and promoted search use the backend filter names without dropping zero prices or location', () => {
  assert.deepEqual(propertyQuery({ search: 'Kampala', min_price: 0, max_price: 500000, latitude: 0, longitude: 32,
    radius_km: 10, category: 'rent', amenities: ['Parking'], currency: 'UGX' }), {
    q: 'Kampala', price_min: 0, price_max: 500000, lat: 0, lng: 32, radius_km: 10,
    category: 'rent', amenities: ['Parking'], currency: 'UGX',
  });
});
