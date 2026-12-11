export const LAND_MINIMUM_SQM = 450;
export const SQUARE_METRES_PER_UNIT: Record<string, number> = {
  sqm: 1, sqft: 0.09290304, acres: 4046.8564224, hectares: 10000,
};

export function ugandaLand(country: string, asset: string): boolean {
  return asset === 'land' && ['uganda', 'ug', 'uga', 'republic of uganda'].includes(country.trim().toLowerCase());
}

export function minimumLandArea(unit: string): number | undefined {
  const factor = Object.hasOwn(SQUARE_METRES_PER_UNIT, unit) ? SQUARE_METRES_PER_UNIT[unit] : undefined;
  return factor ? Math.ceil(LAND_MINIMUM_SQM / factor * 1e8) / 1e8 : undefined;
}

export function minimumLandLabel(unit: string): string {
  return (minimumLandArea(unit) ?? LAND_MINIMUM_SQM).toFixed(8).replace(/0+$/, '').replace(/\.$/, '');
}

export function landAreaGuidance(unit: string): string {
  return `Uganda land: minimum 450 m² (approximately 50 × 100 ft). Enter at least ${minimumLandLabel(unit)} ${unit}.`;
}
