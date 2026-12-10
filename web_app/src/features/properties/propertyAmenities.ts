export const LAND_AMENITIES = ['Road Access', 'Water Available', 'Electricity Available', 'Fenced'];
export const BUILDING_AMENITIES = ['24/7 Security', 'Serviced', 'Generator Backup', 'Elevator Available', 'Self-Contained', 'Separate Yaka Meter', 'Gated Compound', 'Parking', 'Swimming Pool'];
const housingOnly = new Set([...BUILDING_AMENITIES.filter(a => a !== '24/7 Security'), 'Shared Outside Toilet']);
export const amenityOptions = (asset?: string) => asset === 'land' ? LAND_AMENITIES : BUILDING_AMENITIES;
export const cleanAmenities = (asset: string | undefined, values: string[]) =>
  values.filter(value => asset !== 'land' || !housingOnly.has(value));
