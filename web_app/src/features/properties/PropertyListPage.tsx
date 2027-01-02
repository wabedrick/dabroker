import React from 'react';
import { useQuery } from '@tanstack/react-query';
import { Link, useNavigate } from 'react-router-dom';
import { Plus } from 'lucide-react';
import toast from 'react-hot-toast';
import { propertiesApi } from '@/api/properties';
import Browse, { ChoiceChips, toggled, useFilters } from '@/components/listings/Browse';
import { PropertyCard } from '@/components/listings/cards';
import { filterCount, propertySorts, readPropertySearch } from '@/lib/browseSearch';
import { useInfiniteList } from '@/lib/useInfiniteList';
import { formatPrice, getPropertyTypeLabel } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';
import type { Property, PropertyQueryParams } from '@/types';
import { amenityOptions, cleanAmenities } from './propertyAmenities';

const types = ['house', 'apartment', 'land', 'office', 'commercial', 'studio'].map((value) => ({ value, label: getPropertyTypeLabel(value) }));

export default function PropertyListPage() {
  const navigate = useNavigate();
  const isOwner = useAuthStore((state) => state.isOwner)();
  const { search, change } = useFilters();
  const params = readPropertySearch(search);
  const list = useInfiniteList<Property>(['properties', params], (page) => propertiesApi.list({ ...params, page, per_page: 20 }).then((r) => r.data));
  const { data: featured = [] } = useQuery({ queryKey: ['promoted-properties', params],
    queryFn: () => propertiesApi.promoted(params).then((r) => r.data.data), staleTime: 60_000 });
  const [comparing, setComparing] = React.useState<string[]>([]);

  const compare = (id: string) => {
    if (!comparing.includes(id) && comparing.length >= 2) { toast.error('You can compare two properties at a time.'); return; }
    setComparing(toggled(comparing, id));
  };
  const category = (value: 'rent' | 'sale', label: string) => (
    <button type="button" className={`chip${params.category === value ? ' active' : ''}`} aria-pressed={params.category === value}
      onClick={() => change({ category: params.category === value ? null : value })}>{label}</button>
  );

  return <>
    <Browse<Property> title="Properties" hint="Where are you looking?" emptyTitle="No properties found" list={list}
      sorts={propertySorts} sort={params.sort ?? 'recent'} filtersInUse={filterCount(params)}
      chips={<>{category('sale', 'To buy')}{category('rent', 'To rent')}</>}
      filters={(close) => <PropertyFilters params={params} onApply={(filters) => { change(filters); close(); }} />}
      card={(property) => <PropertyCard property={property} comparing={comparing.includes(property.id)} onCompare={() => compare(property.id)} />}
      marker={(property) => ({ id: property.id, title: property.title, price: formatPrice(property.price, property.currency), lat: property.latitude, lng: property.longitude })}
      add={isOwner && <Link className="btn btn-outline btn-sm" to="/properties/new" id="add-property"><Plus size={16} /> List a property</Link>}
      before={featured.length > 0 && (
        <section aria-label="Featured properties" style={{ marginBottom: 40 }}>
          <div className="home-section-title"><h2>Featured properties</h2><span className="small muted">Promoted by their owners</span></div>
          <div className="shelf three">{featured.map((property) => <PropertyCard key={property.id} property={property} />)}</div>
        </section>
      )} />
    {comparing.length > 0 && (
      <div className="compare-bar" role="status">
        <span>{comparing.length} of 2 chosen</span>
        <button type="button" className="btn btn-ghost btn-sm" onClick={() => setComparing([])}>Clear</button>
        <button type="button" className="btn btn-primary btn-sm" disabled={comparing.length !== 2}
          onClick={() => navigate(`/properties/compare?id1=${comparing[0]}&id2=${comparing[1]}`)}>Compare</button>
      </div>
    )}
  </>;
}

function PropertyFilters({ params, onApply }: { params: PropertyQueryParams; onApply: (filters: Record<string, string | string[] | undefined>) => void }) {
  const [type, setType] = React.useState(params.type);
  const [amenities, setAmenities] = React.useState(params.amenities ?? []);
  const [min, setMin] = React.useState(String(params.min_price ?? ''));
  const [max, setMax] = React.useState(String(params.max_price ?? ''));
  return (
    <form className="stack" onSubmit={(event) => { event.preventDefault(); onApply({ type, min, max, amenity: cleanAmenities(type, amenities) }); }}>
      <ChoiceChips label="Type" options={types} chosen={type ? [type] : []} onToggle={(value) => setType(value === type ? undefined : value)} />
      <PriceRange label="Price (UGX)" min={min} max={max} onMin={setMin} onMax={setMax} />
      <ChoiceChips label="Amenities" options={amenityOptions(type).map((value) => ({ value, label: value }))} chosen={amenities} onToggle={(value) => setAmenities(toggled(amenities, value))} />
      <div className="row spread">
        <button type="button" className="btn btn-ghost" onClick={() => onApply({ type: undefined, min: undefined, max: undefined, amenity: undefined })}>Clear all</button>
        <button type="submit" className="btn btn-primary">Show results</button>
      </div>
    </form>
  );
}

export function PriceRange({ label, min, max, onMin, onMax }: { label: string; min: string; max: string; onMin: (value: string) => void; onMax: (value: string) => void }) {
  return (
    <fieldset style={{ border: 'none' }}>
      <legend className="filter-label">{label}</legend>
      <div className="price-range-inputs">
        <label className="form-label">Lowest<input type="number" inputMode="decimal" min="0" className="form-control" placeholder="Any" value={min} onChange={(event) => onMin(event.target.value)} /></label>
        <label className="form-label">Highest<input type="number" inputMode="decimal" min="0" className="form-control" placeholder="Any" value={max} onChange={(event) => onMax(event.target.value)} /></label>
      </div>
    </fieldset>
  );
}
