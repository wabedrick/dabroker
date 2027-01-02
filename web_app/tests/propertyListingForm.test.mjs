import test from 'node:test';
import assert from 'node:assert/strict';
import { listingSchema, listingFields, cleanMetadata, appendFormValue } from '../src/features/properties/propertyListingForm.ts';
const common = { title: 'Demo property', price: 100000, currency: 'UGX', size: 500, size_unit: 'sqm', city: 'Kampala', country: 'Uganda' };
const sale = { tenure: 'mailo', title_status: 'available' };
const rent = { rent_period: 'monthly', min_lease_months: 6 };
const profiles = {
  house: { bedrooms: 3, bathrooms: 2 }, apartment: { bedrooms: 0, bathrooms: 1, floor_number: 0 },
  land: { land_use: 'residential' }, commercial: { commercial_use: 'retail' }, office: { office_layout: 'open_plan' },
  studio: { bathrooms: 1, floor_number: 0 }, warehouse: { ceiling_height: 4, loading_access: 'truck' },
  hostel: { guest_capacity: 20, bathrooms: 2 }, rental: { bedrooms: 0, bathrooms: 1 },
};
for (const [type, details] of Object.entries(profiles)) {
  test(`${type} accepts its profile and rejects missing required details`, () => {
    const data = { ...common, type, category: 'rent', metadata: { ...rent, ...details } };
    assert.equal(listingSchema.safeParse(data).success, true);
    for (const key of Object.keys(details)) {
      const invalid = structuredClone(data);
      delete invalid.metadata[key];
      assert.equal(listingSchema.safeParse(invalid).success, false, key);
    }
  });
}
test('sale and rent terms are distinct and price is always required', () => {
  const data = { ...common, type: 'land', category: 'sale', metadata: { ...sale, land_use: 'agricultural' } };
  assert.equal(listingSchema.safeParse(data).success, true);
  assert.equal(listingSchema.safeParse({ ...data, category: 'rent' }).success, false);
  assert.equal(listingSchema.safeParse({ ...data, price: 0 }).success, false);
  assert.equal(listingSchema.safeParse({ ...data, city: '' }).success, false);
});
test('bank auctions require bank, reference, underlying asset and valid auction date', () => {
  const data = { ...common, type: 'bank_property', category: 'sale', metadata: { ...sale, asset_type: 'land', land_use: 'commercial', bank_name: 'Demo bank', bank_reference: 'DEMO', sale_method: 'auction', auction_date: '2027-06-01' } };
  assert.equal(listingSchema.safeParse(data).success, true);
  assert.equal(listingSchema.safeParse({ ...data, category: 'rent' }).success, false);
  assert.equal(listingSchema.safeParse({ ...data, metadata: { ...data.metadata, auction_date: '2027-02-30' } }).success, false);
  assert.ok(!listingFields(data.type, data.category, data.metadata).some(f => f.key === 'bedrooms'));
});
test('cleaning and multipart serialization preserve custom data and omit hidden fields', () => {
  const metadata = cleanMetadata('land', 'sale', { ...sale, bedrooms: 3, rent_period: 'monthly', land_use: 'residential', whatsapp: '+256700000000' });
  assert.equal(metadata.bedrooms, undefined);
  assert.equal(metadata.rent_period, undefined);
  assert.equal(metadata.whatsapp, '+256700000000');
  const form = new FormData();
  appendFormValue(form, 'metadata', metadata);
  assert.equal(form.get('metadata[land_use]'), 'residential');
  assert.equal(form.get('metadata[listing_form_version]'), '2');
  assert.equal(form.has('metadata'), false);
});

test('cleared optional fields are serialized as null to remove old values', () => {
  const metadata = cleanMetadata('land', 'rent', { ...rent, land_use: 'residential', security_deposit: '' });
  assert.ok(Object.hasOwn(metadata, 'security_deposit'));
  assert.equal(metadata.security_deposit, null);
  const form = new FormData();
  appendFormValue(form, 'metadata', metadata);
  assert.equal(form.get('metadata[security_deposit]'), '');
});

test('rents use monthly billing, default UGX and optional area for buildings', () => {
  const { currency, size, size_unit, ...base } = common;
  const data = { ...base, type: 'house', category: 'rent', metadata: { bedrooms: 2, bathrooms: 1, min_lease_months: 6 } };
  const result = listingSchema.parse(data);
  assert.equal(result.currency, 'UGX');
  assert.equal(cleanMetadata(data.type, data.category, data.metadata).rent_period, 'monthly');
  assert.ok(!listingFields(data.type, data.category, data.metadata).some(f => f.key === 'rent_period'));
  assert.equal(listingSchema.safeParse({ ...data, metadata: { ...data.metadata, rent_period: 'weekly' } }).success, false);
  assert.equal(listingSchema.safeParse({ ...data, size: -1 }).success, false);
});
test('land and bank-owned land require plot area while other assets do not', () => {
  const { size, ...base } = common;
  const data = { ...base, type: 'land', category: 'sale', metadata: { ...sale, land_use: 'residential' } };
  assert.equal(listingSchema.safeParse(data).success, false);
  assert.equal(listingSchema.safeParse({ ...data, size: 450 }).success, true);
  assert.equal(listingSchema.safeParse({ ...data, type: 'bank_property', metadata: { ...data.metadata, asset_type: 'land', bank_name: 'Demo', bank_reference: 'D-1', sale_method: 'direct_sale' } }).success, false);
});
test('a saved property with no address, region, description or date can be edited again', () => {
  const data = { ...common, type: 'house', category: 'rent', description: null, address: null, state: null, available_from: null, metadata: { ...rent, bedrooms: 3, bathrooms: 2 } };
  assert.equal(listingSchema.safeParse(data).success, true);
});
