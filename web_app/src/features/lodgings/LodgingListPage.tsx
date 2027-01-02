import React from 'react';
import { Link } from 'react-router-dom';
import { CalendarDays, Plus, Users } from 'lucide-react';
import { lodgingsApi } from '@/api/lodgings';
import Browse, { ChoiceChips, toggled, useFilters } from '@/components/listings/Browse';
import { LodgingCard } from '@/components/listings/cards';
import { localDate } from '@/lib/booking';
import { filterCount, lodgingSorts, readLodgingSearch } from '@/lib/browseSearch';
import { useInfiniteList } from '@/lib/useInfiniteList';
import { formatPrice } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';
import type { Lodging, LodgingQueryParams } from '@/types';
import { PriceRange } from '@/features/properties/PropertyListPage';
import { lodgingAmenities, lodgingTypes } from './lodgingOptions';

export default function LodgingListPage() {
  const isHost = useAuthStore((state) => state.isHost)();
  const { search, change } = useFilters();
  const params = readLodgingSearch(search, localDate(new Date()));
  const list = useInfiniteList<Lodging>(['lodgings', params], (page) => lodgingsApi.list({ ...params, page }).then((r) => r.data));
  const stay = new URLSearchParams(['from', 'to', 'guests'].flatMap((key) => (search.get(key) ? [[key, search.get(key)!]] : []))).toString();

  return (
    <Browse<Lodging> title="Places to stay" hint="Where would you like to stay?" emptyTitle="No places found" list={list}
      sorts={lodgingSorts} sort={params.sort_by ?? (params.latitude != null ? 'nearest' : 'default')}
      filtersInUse={filterCount(params) + (params.check_in ? 1 : 0) + (params.guests ? 1 : 0)}
      extraFields={<StayFields from={params.check_in} to={params.check_out} guests={params.guests} />}
      chips={lodgingTypes.map(({ value, label }) => (
        <button key={value} type="button" className={`chip${params.type === value ? ' active' : ''}`} aria-pressed={params.type === value}
          onClick={() => change({ type: params.type === value ? null : value })}>{label}</button>
      ))}
      filters={(close) => <LodgingFilters params={params} onApply={(filters) => { change(filters); close(); }} />}
      card={(lodging) => <LodgingCard lodging={lodging} search={stay && `?${stay}`} />}
      marker={(lodging) => ({ id: lodging.id, title: lodging.title, price: formatPrice(lodging.price_per_night, lodging.currency), lat: lodging.latitude, lng: lodging.longitude })}
      add={isHost && <Link className="btn btn-outline btn-sm" to="/host/lodgings/new"><Plus size={16} /> List a place</Link>} />
  );
}

/** Check-in, check-out and guests, as named fields of the form around them. */
export function StayFields({ from, to, guests }: { from?: string; to?: string; guests?: number }) {
  const today = localDate(new Date());
  const [checkIn, setCheckIn] = React.useState(from ?? '');
  const [checkOut, setCheckOut] = React.useState(to ?? '');
  const dayAfter = (date: string) => { const next = new Date(`${date}T12:00:00`); next.setDate(next.getDate() + 1); return localDate(next); };
  return <>
    <div className="search-field"><CalendarDays size={20} aria-hidden="true" />
      <label>Check-in<input name="from" type="date" min={today} value={checkIn} required={!!checkOut} onChange={(event) => {
        setCheckIn(event.target.value);
        if (event.target.value && (!checkOut || checkOut <= event.target.value)) setCheckOut(dayAfter(event.target.value));
      }} /></label>
    </div>
    <div className="search-field"><CalendarDays size={20} aria-hidden="true" />
      <label>Check-out<input name="to" type="date" min={checkIn ? dayAfter(checkIn) : today} value={checkOut} required={!!checkIn} onChange={(event) => setCheckOut(event.target.value)} /></label>
    </div>
    <div className="search-field"><Users size={20} aria-hidden="true" />
      <label>Guests<input name="guests" type="number" inputMode="numeric" min={1} max={1000} placeholder="Any" defaultValue={guests ?? ''} /></label>
    </div>
  </>;
}

function LodgingFilters({ params, onApply }: { params: LodgingQueryParams; onApply: (filters: Record<string, string | string[] | undefined>) => void }) {
  const [type, setType] = React.useState(params.type);
  const [amenities, setAmenities] = React.useState(params.amenities ?? []);
  const [min, setMin] = React.useState(String(params.min_price ?? ''));
  const [max, setMax] = React.useState(String(params.max_price ?? ''));
  return (
    <form className="stack" onSubmit={(event) => {
      event.preventDefault();
      const stay = Object.fromEntries(new FormData(event.currentTarget)) as Record<string, string>;
      onApply({ ...stay, type, min, max, amenity: amenities });
    }}>
      <div className="stay-fields"><StayFields from={params.check_in} to={params.check_out} guests={params.guests} /></div>
      <ChoiceChips label="Type" options={lodgingTypes} chosen={type ? [type] : []} onToggle={(value) => setType(value === type ? undefined : value)} />
      <PriceRange label="Price per night (UGX)" min={min} max={max} onMin={setMin} onMax={setMax} />
      <ChoiceChips label="Amenities" options={lodgingAmenities.map((value) => ({ value, label: value }))} chosen={amenities} onToggle={(value) => setAmenities(toggled(amenities, value))} />
      <div className="row spread">
        <button type="button" className="btn btn-ghost" onClick={() => onApply({ type: undefined, min: undefined, max: undefined, amenity: undefined, from: undefined, to: undefined, guests: undefined })}>Clear all</button>
        <button type="submit" className="btn btn-primary">Show results</button>
      </div>
    </form>
  );
}
