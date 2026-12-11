import assert from 'node:assert/strict';
import test from 'node:test';
import { formatArea } from '../src/lib/utils.ts';
import { minimumLandArea, SQUARE_METRES_PER_UNIT } from '../src/features/properties/landPlotArea.ts';
import { listingSchema } from '../src/features/properties/propertyListingForm.ts';

const plot = { title: 'Plot', type: 'land', category: 'sale', price: 100000, currency: 'UGX',
  city: 'Kampala', country: 'Uganda', size: 450, size_unit: 'sqm',
  metadata: { land_use: 'residential', tenure: 'mailo', title_status: 'available' } };

test('450 sqm minimum uses matching boundaries in all supported units', () => {
  const limits = { sqm: 450, sqft: 4843.75968752, acres: 0.11119743, hectares: .045 };
  for (const [unit, minimum] of Object.entries(limits)) {
    assert.equal(minimumLandArea(unit), minimum);
    assert.ok(minimum * SQUARE_METRES_PER_UNIT[unit] >= 450);
    assert.equal(listingSchema.safeParse({ ...plot, size: minimum, size_unit: unit }).success, true);
    assert.equal(listingSchema.safeParse({ ...plot, size: minimum - 1e-8, size_unit: unit }).success, false);
  }
});
test('the rule applies to Uganda land and underlying bank land, not building floor area or other countries', () => {
  for (const country of ['Uganda', ' ug ', 'UGA', 'Republic of Uganda']) {
    assert.equal(listingSchema.safeParse({ ...plot, country, size: 449 }).success, false);
  }
  assert.equal(listingSchema.safeParse({ ...plot, country: 'Kenya', size: 1 }).success, true);
  assert.equal(listingSchema.safeParse({ ...plot, category: 'rent', size: 449, metadata: { land_use: 'commercial', min_lease_months: 6 } }).success, false);
  const bank = { ...plot, type: 'bank_property', size: 449, metadata: { ...plot.metadata, asset_type: 'land', bank_name: 'Demo', bank_reference: 'D-1', sale_method: 'direct_sale' } };
  assert.equal(listingSchema.safeParse(bank).success, false);
  assert.equal(listingSchema.safeParse({ ...bank, size: 450 }).success, true);
  assert.equal(listingSchema.safeParse({ ...plot, type: 'house', size: 100, metadata: { ...plot.metadata, bedrooms: 2, bathrooms: 1 } }).success, true);
});

test('stored decimal plot sizes display without lost precision or trailing zeros', () => {
  assert.equal(formatArea('0.11119743'), '0.11119743');
  assert.equal(formatArea('0.04500000'), '0.045');
  assert.equal(formatArea('450.00000000'), '450');
});
