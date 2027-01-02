import { Gavel } from 'lucide-react';
import { useSearchParams } from 'react-router-dom';
import { auctionsApi } from '@/api/auctions';
import ExploreSwitch from '@/components/layout/ExploreSwitch';
import { AuctionCard } from '@/components/listings/cards';
import LoadMore from '@/components/ui/LoadMore';
import { CardsLoading, EmptyState, ErrorState } from '@/components/ui/States';
import { useInfiniteList } from '@/lib/useInfiniteList';
import { useNow } from '@/lib/useNow';
import type { Auction } from '@/types';

const filters = { all: 'All', live: 'Live', upcoming: 'Upcoming', ended: 'Ended' } as const;
type Status = keyof typeof filters;

export default function AuctionListPage() {
  const now = useNow();
  const [search, setSearch] = useSearchParams();
  const asked = search.get('status') ?? 'all';
  const status: Status = asked in filters ? asked as Status : 'all';
  const list = useInfiniteList<Auction>(['auctions', status], (page) => auctionsApi.list({ page, status }).then((r) => r.data), { refetchInterval: 20_000 });
  return (
    <div className="page-content page-enter">
      <div className="container">
        <div className="browse-head">
          <div><h1 className="detail-title">Auctions</h1><p className="muted">Verified people can bid on property while an auction is live.</p></div>
          <ExploreSwitch />
        </div>
        <div className="chip-row" style={{ marginBottom: 24 }}>
          {(Object.keys(filters) as Status[]).map((key) => (
            <button key={key} type="button" className={`chip${status === key ? ' active' : ''}`} aria-pressed={status === key}
              onClick={() => setSearch(key === 'all' ? {} : { status: key }, { replace: true })}>{filters[key]}</button>
          ))}
        </div>
        {list.isLoading ? <CardsLoading cards={4} />
          : list.isError && list.items.length === 0 ? <ErrorState title="We could not load auctions" error={list.error} retry={() => void list.refetch()} />
            : list.items.length === 0 ? <EmptyState icon={Gavel} title={status === 'all' ? 'No auctions yet' : `No ${filters[status].toLowerCase()} auctions`} text="New auctions appear here as soon as they are scheduled." />
              : <div className="listing-grid">{list.items.map((auction) => <AuctionCard key={auction.public_id} auction={auction} now={now} />)}</div>}
        <LoadMore list={list} />
      </div>
    </div>
  );
}
