import { formatDate } from '../../lib/utils.ts';

const normal = (key: string) => key.trim().toLowerCase().replace(/[-\s]+/g, '_');
const words = (key: string) => { const text = key.replace(/[_-]+/g, ' ').trim(); return text.charAt(0).toUpperCase() + text.slice(1); };

export function factText(value: unknown): string {
  if (value == null) return '';
  if (typeof value === 'boolean') return value ? 'Yes' : 'No';
  if (typeof value === 'number') return new Intl.NumberFormat('en-US').format(value);
  if (Array.isArray(value)) return value.map(factText).filter(Boolean).join(', ');
  if (typeof value === 'object') return '';
  const text = String(value).trim();
  if (text.toLowerCase() === 'null') return '';
  return /^\d{4}-\d{2}-\d{2}/.test(text) && !Number.isNaN(Date.parse(text)) ? formatDate(text)
    // Choices are stored as names such as not_available.
    : /^[a-z]+(_[a-z]+)*$/.test(text) ? words(text) : text;
}

// The label shown, the exact names owners' answers are stored under, and parts of names as a fallback.
const keyFacts: [string, string[], string[]][] = [
  ['Beds', ['bedrooms', 'beds', 'bed_rooms', 'bedroom_count'], []],
  ['Baths', ['bathrooms', 'baths', 'bath_rooms', 'bathroom_count'], []],
  ['Parking', ['parking', 'parking_spaces', 'garage', 'garage_spaces'], []],
  ['Floor', ['floor', 'floor_number', 'level'], []],
  ['Furnishing', ['furnished', 'furnishing', 'furnish_status'], ['furnish']],
  ['Pets', ['pet_friendly', 'pets_allowed', 'pets'], ['pet']],
  ['Fees', ['hoa_fee', 'association_fee', 'maintenance_fee'], ['hoa', 'fee', 'maintenance']],
  ['Lot', ['lot_size', 'land_size', 'plot_size'], ['lot', 'plot']],
];
// Said elsewhere on the page, or meant for the app itself.
const hidden = new Set(['pivot', 'deleted_at', 'promotion_label', 'subscription_priority', 'owner_identity_verified', 'listing_form_version', 'rent_period']);

export interface Fact { label: string; value: string }

/** What an owner filled in, split into the headline facts and the remaining details. */
export function propertyFacts(metadata: Record<string, unknown> = {}): { key: Fact[]; rest: Fact[] } {
  const entries = Object.entries(metadata)
    .map(([name, value]) => ({ name: normal(name), label: words(name), value: factText(value) }))
    .filter(({ name, value }) => value !== '' && !name.startsWith('_') && !name.includes('internal') && !hidden.has(name));
  const used = new Set<string>();
  const key = keyFacts.flatMap(([label, names, parts]) => {
    const found = entries.find(({ name }) => !used.has(name) && names.includes(name))
      ?? entries.find(({ name }) => !used.has(name) && parts.some((part) => name.split('_').includes(part)));
    if (!found) return [];
    used.add(found.name);
    return [{ label, value: found.value }];
  });
  const rest = entries.filter(({ name }) => !used.has(name)).map(({ label, value }) => ({ label, value }))
    .sort((a, b) => a.label.localeCompare(b.label));
  return { key, rest };
}
