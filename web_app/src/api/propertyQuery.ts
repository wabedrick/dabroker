import type { PropertyQueryParams } from '../types';

export function propertyQuery(params: PropertyQueryParams = {}) {
  const { search, min_price, max_price, latitude, longitude, ...rest } = params;
  return { ...rest, q: search, price_min: min_price, price_max: max_price, lat: latitude, lng: longitude };
}
