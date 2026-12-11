function coordinate(value: unknown): number {
  if (typeof value === 'number') return value;
  if (typeof value === 'string' && /^[+-]?(?:\d+\.?\d*|\.\d+)(?:e[+-]?\d+)?$/i.test(value.trim())) return Number(value);
  return NaN;
}

// Laravel decimal casts serialize coordinates as strings; normalize at the boundary.
export function mapPoint(latitude: unknown, longitude: unknown): { lat: number; lng: number } | null {
  const lat = coordinate(latitude), lng = coordinate(longitude);
  return Number.isFinite(lat) && Number.isFinite(lng) && Math.abs(lat) <= 90 && Math.abs(lng) <= 180 ? { lat, lng } : null;
}

export function validMapCoordinates(lat: unknown, lng: unknown): boolean {
  return mapPoint(lat, lng) !== null;
}

export function mapDirections(lat: number, lng: number): string {
  const query = new URLSearchParams({ api: '1', destination: `${lat},${lng}` });
  return `https://www.google.com/maps/dir/?${query}`;
}
