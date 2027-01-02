import { z } from 'zod';
import { ugandaLand, minimumLandArea, landAreaGuidance } from './landPlotArea.ts';

export const PROPERTY_TYPES = ['house', 'apartment', 'land', 'commercial', 'office', 'studio', 'warehouse', 'rental', 'hostel', 'bank_property'];
export const ASSET_TYPES = PROPERTY_TYPES.filter(t => !['rental', 'bank_property'].includes(t));
export const label = (value: string) => value.split('_').map(w => w.charAt(0).toUpperCase() + w.slice(1)).join(' ');
export interface DetailField { key: string; label: string; required?: boolean; options?: string[]; number?: boolean; integer?: boolean; min?: number; max?: number; maxLength?: number; date?: boolean }
const managedKeys = ['bedrooms', 'bathrooms', 'floor_number', 'building_name', 'land_use', 'tenure', 'title_status', 'rent_period', 'min_lease_months', 'security_deposit', 'commercial_use', 'office_layout', 'ceiling_height', 'loading_access', 'guest_capacity', 'asset_type', 'bank_name', 'bank_reference', 'sale_method', 'auction_date'];
export function assetType(type: string, metadata: Record<string, unknown>) {
  return type === 'bank_property' ? String(metadata.asset_type || 'house') : type;
}
export function listingFields(type: string, category: string, values: Record<string, unknown>): DetailField[] {
  const asset = assetType(type, values);
  const fields: DetailField[] = [];
  const add = (field: DetailField) => fields.push({ required: true, ...field });
  if (type === 'bank_property') {
    add({ key: 'asset_type', label: 'Property the bank is selling', options: ASSET_TYPES });
    add({ key: 'bank_name', label: 'Bank name' });
    add({ key: 'bank_reference', label: 'Listing / asset reference', maxLength: 100 });
    add({ key: 'sale_method', label: 'Sale method', options: ['direct_sale', 'auction'] });
    if (values.sale_method === 'auction') add({ key: 'auction_date', label: 'Auction date', date: true });
  }
  if (['house', 'apartment', 'rental'].includes(asset)) add({ key: 'bedrooms', label: 'Bedrooms', number: true, integer: true, min: asset === 'house' ? 1 : 0, max: 1000 });
  if (asset !== 'land') add({ key: 'bathrooms', label: 'Bathrooms', number: true, integer: true, min: ['commercial', 'office', 'warehouse'].includes(asset) ? 0 : 1, max: 1000, required: !['commercial', 'office', 'warehouse'].includes(asset) });
  if (['apartment', 'studio'].includes(asset)) {
    add({ key: 'floor_number', label: 'Floor number (0 = ground)', number: true, integer: true, max: 200 });
    add({ key: 'building_name', label: 'Building name', required: false });
  }
  if (asset === 'land') add({ key: 'land_use', label: 'Land use', options: ['residential', 'commercial', 'agricultural', 'industrial', 'mixed_use', 'other'] });
  if (asset === 'commercial') add({ key: 'commercial_use', label: 'Commercial use', options: ['retail', 'office', 'mixed', 'industrial', 'hospitality', 'other'] });
  if (asset === 'office') add({ key: 'office_layout', label: 'Office layout', options: ['open_plan', 'partitioned', 'shared'] });
  if (asset === 'warehouse') {
    add({ key: 'ceiling_height', label: 'Ceiling height (metres)', number: true, min: 0.000001, max: 100 });
    add({ key: 'loading_access', label: 'Loading access', options: ['truck', 'light_vehicle', 'none'] });
  }
  if (asset === 'hostel') add({ key: 'guest_capacity', label: 'Guest capacity', number: true, integer: true, min: 1, max: 10000 });
  if (category === 'rent') {
    add({ key: 'min_lease_months', label: 'Minimum lease (months)', number: true, integer: true, min: 1, max: 1200 });
    add({ key: 'security_deposit', label: 'Security deposit (listing currency)', number: true, required: false });
  } else {
    add({ key: 'tenure', label: 'Land tenure', options: ['freehold', 'leasehold', 'mailo', 'customary', 'other', 'unknown'] });
    add({ key: 'title_status', label: 'Title document status', options: ['available', 'pending', 'not_available', 'unknown'] });
  }
  return fields;
}
export function cleanMetadata(type: string, category: string, values: Record<string, unknown>) {
  const result = Object.fromEntries(Object.entries(values).filter(([key]) => !managedKeys.includes(key)));
  for (const field of listingFields(type, category, values)) {
    const value = values[field.key];
    if (value != null && String(value).trim() !== '') result[field.key] = field.number ? Number(value) : String(value).trim();
    else if (!field.required) result[field.key] = null;
  }
  if (category === 'rent') result.rent_period = 'monthly';
  result.listing_form_version = 2;
  return result;
}
export const listingSchema = z.object({
  title: z.string().trim().min(1, 'Title is required').max(150),
  description: z.string().nullish(),
  price: z.number({ error: 'Enter a positive amount' }).positive('Enter a positive amount'),
  currency: z.string().length(3).default('UGX'),
  category: z.enum(['rent', 'sale']),
  type: z.string().refine(t => PROPERTY_TYPES.includes(t), 'Select a property type'),
  address: z.string().nullish(),
  city: z.string().trim().min(1, 'City is required').max(120),
  state: z.string().nullish(),
  country: z.string().trim().min(1, 'Country is required').max(120),
  size: z.number({ error: 'Enter a positive area' }).positive('Enter a positive area').nullable().optional(),
  size_unit: z.enum(['sqm', 'sqft', 'acres', 'hectares']).nullable().optional(),
  house_age: z.number({ error: 'Enter 0 to 200 years' }).int('Enter whole years').min(0, 'Enter 0 to 200 years').max(200, 'Enter 0 to 200 years').nullable().optional(),
  available_from: z.string().nullish(),
  metadata: z.record(z.string(), z.unknown()).default({}),
}).superRefine((data, ctx) => {
  if (assetType(data.type, data.metadata) === 'land' && data.size == null) ctx.addIssue({ code: 'custom', path: ['size'], message: 'Plot area is required for land' });
  if (data.size != null && !data.size_unit) ctx.addIssue({ code: 'custom', path: ['size_unit'], message: 'Select an area unit' });
  if (data.size != null && data.size_unit && ugandaLand(data.country, assetType(data.type, data.metadata))) {
    const minimum = minimumLandArea(data.size_unit);
    if (minimum !== undefined && data.size < minimum) ctx.addIssue({ code: 'custom', path: ['size'], message: landAreaGuidance(data.size_unit) });
  }
  if (data.category === 'rent' && data.metadata.rent_period != null && data.metadata.rent_period !== 'monthly') ctx.addIssue({ code: 'custom', path: ['metadata', 'rent_period'], message: 'Enter rent per month' });
  if ((data.type === 'bank_property' && data.category !== 'sale') || (data.type === 'rental' && data.category !== 'rent')) {
    ctx.addIssue({ code: 'custom', path: ['category'], message: data.type === 'bank_property' ? 'Bank properties must be for sale' : 'Rental properties must be for rent' });
  }
  for (const field of listingFields(data.type, data.category, data.metadata)) {
    const value = String(data.metadata[field.key] ?? '').trim();
    let error: string | undefined;
    if (!value) error = field.required ? `${field.label} is required` : undefined;
    else if (field.options && !field.options.includes(value)) error = `Choose ${field.label}`;
    else if (field.number && (!Number.isFinite(Number(value)) || Number(value) < (field.min ?? 0) || Number(value) > (field.max ?? 1e12) || (field.integer && !/^\d+$/.test(value)))) error = `Enter a valid ${field.label.toLowerCase()}`;
    else if (field.date && (!/^\d{4}-\d{2}-\d{2}$/.test(value) || !Number.isFinite(Date.parse(value)) || new Date(value).toISOString().slice(0, 10) !== value)) error = 'Enter a valid date';
    else if (!field.number && value.length > (field.maxLength ?? 150)) error = `Use at most ${field.maxLength ?? 150} characters`;
    if (error) ctx.addIssue({ code: 'custom', path: ['metadata', field.key], message: error });
  }
});

/** Laravel parses bracketed multipart keys into nested arrays. */
export function appendFormValue(form: FormData, key: string, value: unknown): void {
  if (value != null && typeof value === 'object') {
    for (const [child, item] of Object.entries(value)) appendFormValue(form, `${key}[${child}]`, item);
  } else form.append(key, value == null ? '' : String(value));
}
