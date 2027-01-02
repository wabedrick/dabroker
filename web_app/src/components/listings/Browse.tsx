import React from 'react';
import { List, LocateFixed, Map as MapIcon, Search, SlidersHorizontal, X } from 'lucide-react';
import { useSearchParams } from 'react-router-dom';
import toast from 'react-hot-toast';
import ExploreSwitch from '@/components/layout/ExploreSwitch';
import Dialog from '@/components/safety/Dialog';
import LoadMore from '@/components/ui/LoadMore';
import { CardsLoading, EmptyState, ErrorState } from '@/components/ui/States';
import { approximate, withFilters } from '@/lib/browseSearch';
import type { useInfiniteList } from '@/lib/useInfiniteList';
import type { MapListing } from './ListingsMap';

const ListingsMap = React.lazy(() => import('./ListingsMap'));

export type Filters = Record<string, string | number | string[] | undefined | null>;

/** Filters kept in the address. */
export function useFilters() {
  const [search, setSearch] = useSearchParams();
  const change = (changes: Filters) => setSearch(withFilters(search, changes), { preventScrollReset: true });
  return { search, change };
}

export interface BrowseProps<T extends { id: string; title: string }> {
  title: string;
  hint: string;
  list: ReturnType<typeof useInfiniteList<T>>;
  chips: React.ReactNode;
  sorts: Record<string, string>;
  sort: string;
  filtersInUse: number;
  /** Extra inputs beside the search box, by field name. */
  extraFields?: React.ReactNode;
  filters: (close: () => void) => React.ReactNode;
  card: (item: T) => React.ReactNode;
  marker: (item: T) => MapListing;
  before?: React.ReactNode;
  add?: React.ReactNode;
  emptyTitle: string;
}

/** Search, filters, and the results as a grid or on a map. Properties and stays share it. */
export default function Browse<T extends { id: string; title: string }>(props: BrowseProps<T>) {
  const { search, change } = useFilters();
  const { list } = props;
  const [filtering, setFiltering] = React.useState(false);
  const [locating, setLocating] = React.useState(false);
  const [selected, setSelected] = React.useState<string>();
  const onMap = search.get('view') === 'map';
  const query = search.get('q') ?? '';
  const near = search.has('lat') && search.has('lng');
  const center = near ? { lat: Number(search.get('lat')), lng: Number(search.get('lng')) } : undefined;
  const chosen = list.items.find((item) => item.id === selected);
  const markers = React.useMemo(() => list.items.map(props.marker), [list.data]); // eslint-disable-line react-hooks/exhaustive-deps

  function submit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    // Typing a place replaces a search around a position.
    change({ lat: null, lng: null, radius: null, ...Object.fromEntries(new FormData(event.currentTarget)) as Filters });
  }

  function nearMe() {
    if (near) { change({ lat: null, lng: null, radius: null }); return; }
    if (!navigator.geolocation) { toast.error('This browser cannot share your area.'); return; }
    setLocating(true);
    navigator.geolocation.getCurrentPosition(({ coords }) => {
      setLocating(false);
      change({ lat: approximate(coords.latitude), lng: approximate(coords.longitude), radius: 25, q: null, sort: null });
    }, (error) => {
      setLocating(false);
      toast.error(error.code === error.PERMISSION_DENIED ? 'Allow location for this site in your browser to see what is near you.' : 'We could not find your area. Try again.');
    }, { enableHighAccuracy: false, timeout: 15_000, maximumAge: 600_000 });
  }

  const results = list.isLoading ? <CardsLoading />
    : list.isError && list.items.length === 0 ? <ErrorState title="We could not load this page" error={list.error} retry={() => void list.refetch()} />
      : list.items.length === 0 ? (
        <EmptyState icon={Search} title={props.emptyTitle} text="Try another place, or remove some filters.">
          <button type="button" className="btn btn-secondary" onClick={() => change(Object.fromEntries([...search.keys()].filter((key) => key !== 'view').map((key) => [key, null])))}>Clear search</button>
        </EmptyState>
      ) : <>
        <div className="listing-grid">{list.items.map((item) => <React.Fragment key={item.id}>{props.card(item)}</React.Fragment>)}</div>
        <LoadMore list={list} />
      </>;

  return (
    <div className="page-content page-enter">
      <div className="container">
        <div className="browse-head">
          <h1 className="detail-title">{props.title}</h1>
          <ExploreSwitch />
        </div>
        <form className="browse-search" role="search" onSubmit={submit} key={search.toString()}>
          <div className="search-field wide">
            <Search size={20} aria-hidden="true" />
            <label><span className="sr-only">{props.hint}</span><input name="q" type="search" defaultValue={query} placeholder={props.hint} maxLength={100} /></label>
          </div>
          {props.extraFields}
          <button type="submit" className="btn btn-primary">Search</button>
        </form>
        <div className="browse-tools">
          <div className="chip-row">
            <button type="button" className={`chip${props.filtersInUse ? ' active' : ''}`} onClick={() => setFiltering(true)}>
              <SlidersHorizontal size={16} /> Filters{props.filtersInUse > 0 && ` (${props.filtersInUse})`}
            </button>
            <button type="button" className={`chip${near ? ' active' : ''}`} aria-pressed={near} disabled={locating} onClick={nearMe}>
              {near ? <X size={16} /> : <LocateFixed size={16} />} {locating ? 'Finding your area…' : near ? 'This area' : 'Near me'}
            </button>
            {props.chips}
          </div>
          <select aria-label="Sort" className="desktop-sort" value={props.sort} onChange={(event) => change({ sort: event.target.value })}>
            {Object.entries(props.sorts).filter(([key]) => key !== 'nearest' || near).map(([key, label]) => <option key={key} value={key}>{label}</option>)}
          </select>
          <button type="button" className="btn btn-secondary btn-sm" onClick={() => { setSelected(undefined); change({ view: onMap ? null : 'map' }); }}>
            {onMap ? <List size={17} /> : <MapIcon size={17} />} {onMap ? 'List' : 'Map'}
          </button>
        </div>
        {!onMap && props.add && <div className="row" style={{ justifyContent: 'flex-end', margin: '-8px 0 16px' }}>{props.add}</div>}
        {onMap ? (
          <div className="map-layout">
            <div className="map-results">{results}</div>
            <section className="map-panel" aria-label="Map of results">
              <React.Suspense fallback={<div className="skeleton" style={{ height: '100%' }} />}>
                <ListingsMap listings={markers} center={center} selected={selected} onSelect={setSelected}
                  onSearchArea={(area) => { setSelected(undefined); change({ ...area, q: null, sort: null }); }} />
              </React.Suspense>
              {chosen && (
                <div className="map-preview" ref={showPreview}>
                  <button type="button" className="icon-btn" aria-label="Close" onClick={() => setSelected(undefined)}><X size={18} /></button>
                  {props.card(chosen)}
                </div>
              )}
            </section>
          </div>
        ) : <>{props.before}{results}</>}
      </div>
      {filtering && <Dialog title="Filters" onClose={() => setFiltering(false)}>{props.filters(() => setFiltering(false))}</Dialog>}
    </div>
  );
}

/** A titled row of choices inside the filters. */
export function ChoiceChips<T extends string>({ label, options, chosen, onToggle }: {
  label: string; options: { value: T; label: string }[]; chosen: T[]; onToggle: (value: T) => void;
}) {
  return (
    <fieldset style={{ border: 'none' }}>
      <legend className="filter-label">{label}</legend>
      <div className="row" style={{ gap: 8 }}>
        {options.map((option) => (
          <button key={option.value} type="button" className={`chip${chosen.includes(option.value) ? ' active' : ''}`}
            aria-pressed={chosen.includes(option.value)} onClick={() => onToggle(option.value)}>{option.label}</button>
        ))}
      </div>
    </fieldset>
  );
}

export const toggled = <T,>(items: T[], item: T): T[] => (items.includes(item) ? items.filter((other) => other !== item) : [...items, item]);

/** On a phone the map is taller than the screen, so bring the chosen place into view. */
function showPreview(preview: HTMLDivElement | null) {
  preview?.scrollIntoView({ block: 'nearest' });
}
