import React from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Link, useLocation, useParams } from 'react-router-dom';
import { Gavel, MapPin, ShieldCheck } from 'lucide-react';
import toast from 'react-hot-toast';
import { auctionsApi } from '@/api/auctions';
import { DetailTools, ShareButton } from '@/components/listings/detail';
import Gallery from '@/components/listings/Gallery';
import ReportButton from '@/components/safety/ReportButton';
import { ErrorState } from '@/components/ui/States';
import { timeLeft } from '@/lib/auctionSchedule';
import { auctionState, minimumAuctionBid, needsIdentityToBid } from '@/lib/auctionState';
import { signInPath } from '@/lib/returnPath';
import { useNow } from '@/lib/useNow';
import { extractApiError, formatDateTime, formatLocation, formatNumber, formatPrice, formatTimeAgo } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';
import { DetailLoading } from '@/features/properties/PropertyDetailPage';

// Word for word what the phone app says.
const standing: Record<string, string> = {
  leading: 'You are currently leading. The result is not final until the auction closes.',
  outbid: 'Your bid has been outbid.',
  won: 'Your bid was selected. Contact the seller about the next steps.',
  not_selected: 'The auction completed and your bid was not selected.',
  unsold: 'The auction ended without a winning bid.',
  cancelled: 'This auction was cancelled.',
  closed: 'Bidding has closed. Refresh for the final result.',
};

export default function AuctionDetailPage() {
  const { id = '' } = useParams();
  const { pathname } = useLocation();
  const user = useAuthStore((state) => state.user);
  const queryClient = useQueryClient();
  const now = useNow();
  const [amount, setAmount] = React.useState('');

  const { data: auction, isLoading, error, refetch } = useQuery({
    queryKey: ['auction', id], queryFn: () => auctionsApi.show(id).then((r) => r.data), refetchInterval: 15_000,
  });
  const bid = useMutation({
    mutationFn: () => auctionsApi.placeBid(id, Number(amount)),
    onSuccess: () => { toast.success(`Your bid of ${auction?.currency ?? ''} ${formatNumber(amount, 0)} is in.`); setAmount(''); },
    onSettled: () => { void queryClient.invalidateQueries({ queryKey: ['auction', id] }); void queryClient.invalidateQueries({ queryKey: ['auctions'] }); },
  });

  if (isLoading) return <DetailLoading />;
  if (!auction) return <div className="page-content"><div className="container"><ErrorState title="We could not open this auction" error={error} retry={() => void refetch()} /></div></div>;

  const state = auctionState(auction, now);
  const mine = user?.id === auction.seller_id;
  const smallest = minimumAuctionBid(auction);
  const property = auction.property;
  const title = property?.title ?? auction.title ?? 'Auction';
  const bids = auction.bid_count ?? 0;
  const message = auction.viewer_bid_status && standing[auction.viewer_bid_status];
  const ready = /^\d+(\.\d{1,2})?$/.test(amount) && Number(amount) >= smallest;

  return (
    <div className="page-content page-enter">
      <div className="container">
        <DetailTools back="/auctions"><ShareButton title={title} />{!mine && property?.id && <ReportButton type="property" id={property.id} label="Report this auction" iconOnly />}</DetailTools>
        <Gallery media={property?.gallery ?? []} title={title} kind="property" canReport={!mine} />
        <div className="detail-layout">
          <div>
            <span className={`badge ${state === 'live' ? 'badge-success' : 'badge-muted'}`}>{{ live: 'Live auction', upcoming: 'Upcoming auction', ended: 'Auction ended' }[state]}</span>
            <h1 className="detail-title" style={{ marginTop: 12 }}>{title}</h1>
            {property?.city && <p className="row muted" style={{ gap: 6, marginTop: 10 }}><MapPin size={18} aria-hidden="true" />{formatLocation(property.city, property.state)}</p>}
            {auction.description && <p className="long-text" style={{ marginTop: 16 }}>{auction.description}</p>}
            {property?.id && <Link className="btn btn-outline" style={{ marginTop: 20 }} to={`/properties/${property.id}`}>See the full property</Link>}
            <section className="detail-section"><h2>Bids</h2>
              {!auction.bids?.length ? <p className="muted">No bids yet.</p> : <dl className="detail-rows">{auction.bids.slice(0, 10).map((item, index) => (
                <div key={item.id}><dt>{index === 0 ? 'Highest bid' : 'Bid'} <span className="small">· {formatTimeAgo(item.created_at)}</span></dt><dd style={{ textAlign: 'right' }}>{auction.currency} {formatNumber(item.amount)}</dd></div>))}</dl>}
            </section>
          </div>
          <aside className="detail-side">
            <div className="side-card stack">
              <div><p className="muted small">{bids ? 'Current bid' : 'Starting price'}</p><p className="detail-price">{formatPrice(bids ? auction.current_price ?? auction.starting_price : auction.starting_price, auction.currency)}</p></div>
              <dl className="fact-grid">
                <div><dt>{state === 'upcoming' ? 'Starts' : state === 'live' ? 'Ends in' : 'Ended'}</dt><dd aria-live="off">{state === 'live' ? timeLeft(auction.end_time, now) : formatDateTime(state === 'upcoming' ? auction.start_time : auction.end_time)}</dd></div>
                <div><dt>Bids</dt><dd>{bids}</dd></div>
              </dl>
              {message && <p className={`notice${auction.viewer_bid_status === 'leading' || auction.viewer_bid_status === 'won' ? ' success' : ''}`} role="status">{message}</p>}
              {mine ? <p className="notice">This is your auction. Owners cannot bid on their own auction.</p>
                : state === 'ended' ? !message && <p className="notice">This auction has ended.</p>
                  : !user ? <Link className="btn btn-primary" id="login-to-bid" to={signInPath(pathname)}>Sign in to bid</Link>
                    : needsIdentityToBid(auction) ? <>
                      <p className="notice"><ShieldCheck size={20} />Only verified people can bid. Send your identity documents once, and bid after our staff approve them.</p>
                      <Link className="btn btn-primary" id="verify-to-bid" to="/profile/verification">Verify your identity</Link>
                    </> : state === 'upcoming' ? <p className="notice">Bidding starts {formatDateTime(auction.start_time)}.</p> : (
                      <form className="stack" onSubmit={(event) => { event.preventDefault(); if (ready && confirm(`Place a bid of ${auction.currency ?? ''} ${formatNumber(amount)} on ${title}?`)) bid.mutate(); }}>
                        <label className="form-label">Your bid ({auction.currency})
                          <input id="bid-amount" type="number" inputMode="decimal" className="form-control" min={smallest} step="0.01" required placeholder={String(smallest)} value={amount} onChange={(event) => setAmount(event.target.value)} />
                        </label>
                        <p className="small muted">The smallest bid now is {auction.currency} {formatNumber(smallest)}.</p>
                        {bid.isError && <p role="alert" className="form-error">{extractApiError(bid.error)}</p>}
                        <button id="place-bid" type="submit" className="btn btn-primary btn-lg" disabled={!ready || bid.isPending}><Gavel size={18} /> {bid.isPending ? 'Placing your bid…' : 'Place bid'}</button>
                      </form>
                    )}
            </div>
          </aside>
        </div>
      </div>
    </div>
  );
}
