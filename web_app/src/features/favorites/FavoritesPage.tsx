import { Heart } from 'lucide-react';
import { Link, useSearchParams } from 'react-router-dom';
import { lodgingsApi } from '@/api/lodgings';
import { propertiesApi } from '@/api/properties';
import { LodgingCard, PropertyCard } from '@/components/listings/cards';
import LoadMore from '@/components/ui/LoadMore';
import PageHeader from '@/components/ui/PageHeader';
import { CardsLoading, EmptyState, ErrorState } from '@/components/ui/States';
import { useInfiniteList } from '@/lib/useInfiniteList';
import type { Lodging, Property } from '@/types';

export default function FavoritesPage() {
  const [search, setSearch] = useSearchParams();
  const stays = search.get('tab') === 'stays';
  const properties = useInfiniteList<Property>(['favorites', 'property'], propertiesApi.favoritesList, { enabled: !stays });
  const lodgings = useInfiniteList<Lodging>(['favorites', 'lodging'], lodgingsApi.favoritesList, { enabled: stays });
  const list = stays ? lodgings : properties;
  return (
    <div className="page-content page-enter"><div className="container">
      <PageHeader title="Saved" />
      <div className="segments" role="group" aria-label="What to show" style={{ marginBottom: 24 }}>
        <button type="button" aria-pressed={!stays} onClick={() => setSearch({}, { replace: true })}>Properties</button>
        <button type="button" aria-pressed={stays} onClick={() => setSearch({ tab: 'stays' }, { replace: true })}>Stays</button>
      </div>
      {list.isLoading ? <CardsLoading cards={4} />
        : list.isError && list.items.length === 0 ? <ErrorState title="We could not load what you saved" error={list.error} retry={() => void list.refetch()} />
          : list.items.length === 0 ? <EmptyState icon={Heart} title={stays ? 'No saved stays' : 'No saved properties'} text="Tap the heart on a listing to keep it here.">
            <Link className="btn btn-primary" to={stays ? '/lodgings' : '/properties'}>{stays ? 'Find a place to stay' : 'Browse properties'}</Link></EmptyState>
            : <div className="listing-grid">{stays
              ? lodgings.items.map((item) => <LodgingCard key={item.id} lodging={{ ...item, is_favorited: true }} />)
              : properties.items.map((item) => <PropertyCard key={item.id} property={{ ...item, is_favorited: true }} />)}</div>}
      <LoadMore list={list} />
    </div></div>
  );
}
