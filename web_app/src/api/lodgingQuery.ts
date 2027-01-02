import type { LodgingQueryParams } from '../types';

/** The names the server reads. It treats any name that is present as a filter, so empty ones stay out. */
export function lodgingQuery(params: LodgingQueryParams = {}) {
  const { radius_km, ...rest } = params;
  return Object.fromEntries(Object.entries({ ...rest, radius: radius_km })
    .filter(([, value]) => value != null && value !== '' && !(Array.isArray(value) && value.length === 0)));
}
