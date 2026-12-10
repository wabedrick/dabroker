import test from 'node:test';
import assert from 'node:assert/strict';
import { amenityOptions, cleanAmenities } from '../src/features/properties/propertyAmenities.ts';

test('land listings and filters offer land amenities without housing options', () => {
  assert.deepEqual(amenityOptions('land'), ['Road Access', 'Water Available', 'Electricity Available', 'Fenced']);
  assert.ok(!amenityOptions('land').includes('Self-Contained'));
  assert.ok(!amenityOptions('land').includes('Separate Yaka Meter'));
  assert.ok(amenityOptions('house').includes('Self-Contained'));
});
test('switching to land drops known housing selections while retaining custom features', () => {
  assert.deepEqual(cleanAmenities('land', ['Self-Contained', 'Separate Yaka Meter', 'Elevator Available', 'Road Access', 'Borehole']), ['Road Access', 'Borehole']);
  assert.deepEqual(cleanAmenities('house', ['Self-Contained']), ['Self-Contained']);
});
