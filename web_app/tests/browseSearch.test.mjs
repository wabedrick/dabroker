import assert from 'node:assert/strict';
import test from 'node:test';
import { approximate, filterCount, mapArea, readLodgingSearch, readPropertySearch, withFilters } from '../src/lib/browseSearch.ts';
const query = (text) => new URLSearchParams(text);

test('property filters are read from the address and bad values are dropped', () => {
  const params = readPropertySearch(query('q=%20Ntinda%20&category=rent&type=house&min=100&max=x&amenity=Pool&amenity=Gym&sort=price_asc'));
  assert.deepEqual([params.search, params.category, params.type, params.min_price, params.max_price, params.amenities, params.sort],
    ['Ntinda', 'rent', 'house', 100, undefined, ['Pool', 'Gym'], 'price_asc']);
  assert.equal(readPropertySearch(query('category=stay&sort=oldest')).category, undefined);
  assert.equal(readPropertySearch(query('sort=nearest')).sort, undefined);
});

test('a place needs both coordinates and searches nearest first', () => {
  const near = readPropertySearch(query('lat=0.31&lng=32.58'));
  assert.deepEqual([near.latitude, near.longitude, near.radius_km, near.sort], [0.31, 32.58, 25, 'nearest']);
  assert.equal(readPropertySearch(query('lat=0.31')).latitude, undefined);
  assert.equal(readPropertySearch(query('lat=&lng=')).latitude, undefined);
  assert.equal(readPropertySearch(query('lat=91&lng=32')).latitude, undefined);
});

test('stay dates are only sent when the server would accept them', () => {
  const today = '2027-01-02';
  const ok = readLodgingSearch(query('from=2027-01-02&to=2027-01-04&guests=2'), today);
  assert.deepEqual([ok.check_in, ok.check_out, ok.guests], ['2027-01-02', '2027-01-04', 2]);
  for (const bad of ['from=2026-12-30&to=2027-01-04', 'from=2027-01-04&to=2027-01-04', 'from=2027-01-04', 'from=soon&to=later', 'guests=1.5']) {
    const params = readLodgingSearch(query(bad), today);
    assert.deepEqual([params.check_in, params.check_out, params.guests], [undefined, undefined, undefined], bad);
  }
});

test('changing a filter keeps the others and removes empty ones', () => {
  const next = withFilters(query('q=Jinja&type=house&amenity=Pool'), { type: undefined, amenity: ['Gym', 'Lift'], min: 5 });
  assert.equal(next.toString(), 'q=Jinja&amenity=Gym&amenity=Lift&min=5');
  assert.equal(filterCount({ type: 'house', min_price: 0, amenities: ['Pool'] }), 3);
});

test('the visible map becomes a centre and a distance, and positions stay approximate', () => {
  const area = mapArea(1, 0, 33, 32);
  assert.deepEqual([area.lat, area.lng, area.radius], [0.5, 32.5, 56]);
  assert.equal(approximate(0.347596), 0.35);
});

test('lodging filters use the names the server reads and leave empty ones out', async () => {
  const { lodgingQuery } = await import('../src/api/lodgingQuery.ts');
  assert.deepEqual(lodgingQuery({ search: 'Jinja', type: '', city: undefined, amenities: [], radius_km: 10, guests: 2 }), { search: 'Jinja', radius: 10, guests: 2 });
});
