import React from 'react';
import { auctionState } from '@/lib/auctionState';
import { useInfiniteQuery, useMutation } from '@tanstack/react-query';
import { useNavigate } from 'react-router-dom';
import { Clock, DollarSign, Gavel, TrendingUp } from 'lucide-react';
import { auctionsApi } from '@/api/auctions';
import { formatPrice, formatDateTime, extractApiError } from '@/lib/utils';
import toast from 'react-hot-toast';
import type { Auction } from '@/types';

export default function AuctionListPage() {
  const navigate = useNavigate();
  const observerRef = React.useRef<HTMLDivElement>(null);
  const [status, setStatus] = React.useState<'all' | 'live' | 'upcoming' | 'ended'>('all');

  const { data, fetchNextPage, hasNextPage, isFetchingNextPage, isLoading, isError, refetch } = useInfiniteQuery({
    queryKey: ['auctions', status],
    queryFn: ({ pageParam = 1 }) => auctionsApi.list({ page: pageParam as number, status }).then((r) => r.data),
    getNextPageParam: (last) => last.current_page < last.last_page ? last.current_page + 1 : undefined,
    initialPageParam: 1,
    refetchInterval: 20_000,
  });

  React.useEffect(() => {
    const el = observerRef.current;
    if (!el) return;
    const obs = new IntersectionObserver(([e]) => { if (e.isIntersecting && hasNextPage && !isFetchingNextPage) fetchNextPage(); }, { threshold: 0.1 });
    obs.observe(el);
    return () => obs.disconnect();
  }, [hasNextPage, isFetchingNextPage, fetchNextPage]);

  const all = data?.pages.flatMap((p) => p.data) ?? [];

  return (
    <div className="page-content page-enter">
      <div className="container">
        <div style={{ padding: '32px 0 24px' }}>
          <h1 style={{ marginBottom: 8 }}><span style={{ color: 'var(--color-primary)' }}>Auctions</span></h1>
          <p style={{ color: 'var(--color-text-muted)' }}>Browse upcoming, live and past property auctions.</p>
        </div>

        <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', marginBottom: 24 }}>
          {(['all', 'live', 'upcoming', 'ended'] as const).map((filter) => <button key={filter} type="button" aria-pressed={status === filter}
            className={`btn ${status === filter ? 'btn-primary' : 'btn-secondary'}`} onClick={() => setStatus(filter)}>{filter[0].toUpperCase() + filter.slice(1)}</button>)}
        </div>
        {isError && <div role="alert" className="empty-state"><p>Could not refresh auctions.</p><button className="btn btn-secondary" onClick={() => refetch()}>Retry</button></div>}
        {isLoading ? (
          <div className="property-grid">{Array.from({ length: 6 }).map((_, i) => <div key={i} className="skeleton" style={{ height: 240, borderRadius: 14 }} />)}</div>
        ) : all.length === 0 ? (
          <div className="empty-state">
            <div className="empty-state-icon"><Gavel size={32} /></div>
            <h3>No auctions in this category</h3>
            <p>Check back soon for upcoming property auctions.</p>
          </div>
        ) : (
          <div className="property-grid">
            {all.map((auction) => <AuctionCard key={auction.public_id} auction={auction} onClick={() => navigate(`/auctions/${auction.public_id}`)} />)}
          </div>
        )}

        <div ref={observerRef} style={{ height: 40 }}>
          {isFetchingNextPage && <div style={{ display: 'flex', justifyContent: 'center', padding: 16 }}><div className="spinner spinner-md" /></div>}
        </div>
      </div>
    </div>
  );
}

function AuctionCard({ auction, onClick }: { auction: Auction; onClick: () => void }) {
  const thumb = auction.property?.gallery?.[0]?.url;
  const endsAt = auction.end_time ? new Date(auction.end_time) : null;
  const state = auctionState(auction);
  const isEnded = state === 'ended';

  return (
    <div className="property-card" role="link" tabIndex={0} onKeyDown={(event) => { if (event.key === 'Enter' || event.key === ' ') { event.preventDefault(); onClick(); } }} onClick={onClick} style={{ cursor: 'pointer' }}>
      <div className="property-card-image">
        {thumb ? <img src={thumb} alt={auction.title ?? ''} loading="lazy" /> : <div style={{ width: '100%', height: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center', background: 'var(--color-surface-2)', fontSize: '3rem' }}><Gavel size={40} /></div>}
        <div className="property-card-badge">
          <span className={`badge ${isEnded ? 'badge-muted' : 'badge-danger'}`}>{state === 'upcoming' ? 'Upcoming' : isEnded ? 'Ended' : 'Live'}</span>
        </div>
      </div>
      <div className="property-card-body">
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start' }}>
          <div style={{ fontWeight: 600, flex: 1 }}>{auction.property?.title ?? auction.title ?? 'Auction'}</div>
          <span className="badge badge-muted" style={{ flexShrink: 0 }}>{auction.bid_count ?? 0} bids</span>
        </div>
        <div style={{ display: 'flex', gap: 12, fontSize: '0.82rem', marginTop: 6 }}>
          <div>
            <div style={{ fontSize: '0.72rem', color: 'var(--color-text-faint)', textTransform: 'uppercase', letterSpacing: '0.05em' }}>Starting</div>
            <div style={{ fontWeight: 600 }}>{formatPrice(auction.starting_price, auction.currency)}</div>
          </div>
          {auction.current_price != null && (
            <div>
              <div style={{ fontSize: '0.72rem', color: 'var(--color-text-faint)', textTransform: 'uppercase', letterSpacing: '0.05em' }}>Current Bid</div>
              <div style={{ fontWeight: 700, color: 'var(--color-primary)' }}>{formatPrice(auction.current_price, auction.currency)}</div>
            </div>
          )}
        </div>
        {endsAt && (
          <div style={{ display: 'flex', alignItems: 'center', gap: 5, fontSize: '0.8rem', color: isEnded ? 'var(--color-text-faint)' : 'var(--color-danger)', marginTop: 6 }}>
            <Clock size={13} /> {state === 'upcoming' ? `Starts ${formatDateTime(auction.start_time)}` : isEnded ? 'Ended' : `Ends ${formatDateTime(auction.end_time)}`}
          </div>
        )}
      </div>
    </div>
  );
}
