import type { LodgingQueryParams, PropertyQueryParams } from '@/types';

// Filters live in the address, so a search can be shared, reloaded and returned to.

const positive = (value: string | null): number | undefined => {
  if (!value?.trim()) return undefined;
  const number = Number(value);
  return Number.isFinite(number) && number >= 0 ? number : undefined;
};
const text = (value: string | null): string | undefined => value?.trim() || undefined;
const isoDate = (value: string | null): string | undefined => (value && /^\d{4}-\d{2}-\d{2}$/.test(value) ? value : undefined);

function place(search: URLSearchParams) {
  const lat = Number(search.get('lat') || NaN), lng = Number(search.get('lng') || NaN);
  if (!Number.isFinite(lat) || !Number.isFinite(lng) || Math.abs(lat) > 90 || Math.abs(lng) > 180) return {};
  return { latitude: lat, longitude: lng, radius_km: Math.min(positive(search.get('radius')) || 25, 500) };
}

export const propertySorts = { recent: 'Newest first', price_asc: 'Price: low to high', price_desc: 'Price: high to low', nearest: 'Nearest first' } as const;
export const lodgingSorts = { default: 'Recommended', price_asc: 'Price: low to high', price_desc: 'Price: high to low', nearest: 'Nearest first' } as const;

export function readPropertySearch(search: URLSearchParams): PropertyQueryParams {
  const near = place(search);
  const sort = text(search.get('sort'));
  const category = search.get('category');
  return {
    search: text(search.get('q')),
    category: category === 'rent' || category === 'sale' ? category : undefined,
    type: text(search.get('type')),
    min_price: positive(search.get('min')),
    max_price: positive(search.get('max')),
    amenities: search.getAll('amenity'),
    ...near,
    sort: sort && sort in propertySorts && (sort !== 'nearest' || near.latitude != null) ? sort : near.latitude != null ? 'nearest' : undefined,
  };
}

export function readLodgingSearch(search: URLSearchParams, today: string): LodgingQueryParams {
  const near = place(search);
  const sort = text(search.get('sort'));
  const checkIn = isoDate(search.get('from')), checkOut = isoDate(search.get('to'));
  // The server refuses past or back-to-front dates; an old link should still show places.
  const dates = checkIn && checkOut && checkIn >= today && checkOut > checkIn ? { check_in: checkIn, check_out: checkOut } : {};
  const guests = positive(search.get('guests'));
  return {
    search: text(search.get('q')),
    type: text(search.get('type')),
    min_price: positive(search.get('min')),
    max_price: positive(search.get('max')),
    ...dates,
    guests: guests && Number.isInteger(guests) && guests <= 1000 ? guests : undefined,
    amenities: search.getAll('amenity'),
    ...near,
    sort_by: sort && sort in lodgingSorts && sort !== 'default' && (sort !== 'nearest' || near.latitude != null) ? sort : undefined,
  };
}

/** The address query with some filters changed. Empty values are removed. */
export function withFilters(search: URLSearchParams, changes: Record<string, string | number | string[] | undefined | null>): URLSearchParams {
  const next = new URLSearchParams(search);
  for (const [key, value] of Object.entries(changes)) {
    next.delete(key);
    for (const item of Array.isArray(value) ? value : [value]) {
      if (item != null && item !== '') next.append(key, String(item));
    }
  }
  return next;
}

/** How many filters behind the Filters button are in use. */
export const filterCount = (params: { type?: string; min_price?: number; max_price?: number; amenities?: string[] }): number =>
  [params.type, params.min_price, params.max_price].filter((value) => value != null).length + (params.amenities?.length ?? 0);

/** The part of the map on screen, as the centre and distance the server searches by. */
export function mapArea(north: number, south: number, east: number, west: number) {
  const lat = (north + south) / 2, lng = (east + west) / 2;
  const height = (north - south) * 111 / 2;
  const width = (east - west) * 111 * Math.cos(lat * Math.PI / 180) / 2;
  return { lat: Number(lat.toFixed(4)), lng: Number(lng.toFixed(4)), radius: Math.min(500, Math.max(1, Math.ceil(Math.max(height, width)))) };
}

/** Whole-area position: two decimals is about one kilometre. */
export const approximate = (value: number): number => Number(value.toFixed(2));
