import React from 'react';
import { auctionState, minimumAuctionBid, needsIdentityToBid } from '@/lib/auctionState';
import { useParams, useNavigate } from 'react-router-dom';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import { ArrowLeft, Gavel, Clock, Users, TrendingUp, Loader2 } from 'lucide-react';
import { auctionsApi } from '@/api/auctions';
import ReportButton from '@/components/safety/ReportButton';
import { useAuthStore } from '@/store/authStore';
import { formatPrice, formatDateTime, formatTimeAgo, extractApiError } from '@/lib/utils';
import toast from 'react-hot-toast';

export default function AuctionDetailPage() {
  const { id } = useParams<{ id: string }>();
  const navigate = useNavigate();
  const { isAuthenticated, user } = useAuthStore();
  const qc = useQueryClient();
  const [bidAmount, setBidAmount] = React.useState('');
  const [now, setNow] = React.useState(Date.now);
  React.useEffect(() => { const clock = window.setInterval(() => setNow(Date.now()), 1000); return () => window.clearInterval(clock); }, []);

  const { data: auction, isLoading } = useQuery({
    queryKey: ['auction', id],
    queryFn: () => auctionsApi.show(id!).then((r) => r.data),
    enabled: !!id,
    refetchInterval: 15_000,
  });

  const { mutate: placeBid, isPending } = useMutation({
    mutationFn: () => auctionsApi.placeBid(id!, Number(bidAmount)).then((r) => r.data),
    onSuccess: () => {
      toast.success(`Bid of ${formatPrice(Number(bidAmount), auction?.currency)} placed!`);
      setBidAmount('');
      qc.invalidateQueries({ queryKey: ['auction', id] });
    },
    onError: (err) => { toast.error(extractApiError(err)); qc.invalidateQueries({ queryKey: ['auction', id] }); },
  });

  if (isLoading) {
    return <div className="page-content"><div className="container"><div className="skeleton" style={{ height: 400, borderRadius: 16 }} /></div></div>;
  }
  if (!auction) return <div className="page-content"><div className="container"><div className="empty-state"><h3>Auction not found</h3></div></div></div>;

  const endsAt = auction.end_time ? new Date(auction.end_time) : null;
  const state = auctionState(auction, now);
  const isEnded = state === 'ended';
  const isOwner = user?.id === auction.seller_id;
  const minBid = minimumAuctionBid(auction);
  const thumb = auction.property?.gallery?.[0]?.url;

  return (
    <div className="page-content page-enter">
      <div className="container">
        <div style={{ display: 'flex', justifyContent: 'space-between', marginBottom: 16 }}>
          <button className="btn btn-ghost btn-sm" onClick={() => navigate(-1)}><ArrowLeft size={16} /> Back</button>
          {!isOwner && auction.property?.id && <ReportButton type="property" id={auction.property.id} label="Report this auction" />}
        </div>

        <div className="auction-detail-layout">
          {/* Left */}
          <div>
            {/* Image */}
            <div style={{ borderRadius: 16, overflow: 'hidden', marginBottom: 24, aspectRatio: '16/9', background: 'var(--color-surface-2)' }}>
              {thumb ? <img src={thumb} alt={auction.title ?? ''} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
                : <div style={{ width: '100%', height: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: '5rem' }}><Gavel size={56} /></div>}
            </div>

            <div style={{ display: 'flex', gap: 10, marginBottom: 12 }}>
              <span className={`badge ${isEnded ? 'badge-muted' : 'badge-danger'}`}>{state === 'upcoming' ? 'Upcoming auction' : isEnded ? 'Auction ended' : 'Live auction'}</span>
              {auction.status && <span className="badge badge-muted">{auction.status}</span>}
            </div>

            <h1 style={{ marginBottom: 8 }}>{auction.property?.title ?? auction.title ?? 'Auction'}</h1>
            {auction.description && <p style={{ color: 'var(--color-text-muted)', lineHeight: 1.8, marginBottom: 24 }}>{auction.description}</p>}

            {/* Bid history */}
            {auction.bids && auction.bids.length > 0 && (
              <div>
                <h3 style={{ marginBottom: 12 }}>Bid History ({auction.bid_count ?? auction.bids.length})</h3>
                <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
                  {auction.bids.slice(0, 10).map((bid, i) => (
                    <div key={bid.id} className="card" style={{ padding: '12px 16px', display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: 12 }}>
                      {i === 0 && <span className="badge badge-primary">Highest</span>}
                      <span style={{ flex: 1, color: 'var(--color-text-muted)', fontSize: '0.85rem' }}>Anonymous</span>
                      <span style={{ fontWeight: 700, color: 'var(--color-primary)' }}>{formatPrice(bid.amount, auction.currency)}</span>
                      <span style={{ fontSize: '0.75rem', color: 'var(--color-text-faint)' }}>{formatTimeAgo(bid.created_at)}</span>
                    </div>
                  ))}
                </div>
              </div>
            )}
          </div>

          {/* Sidebar */}
          <div className="auction-detail-sidebar">
            <div className="card" style={{ padding: 24 }}>
              {/* Prices */}
              <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 14, marginBottom: 20 }}>
                <div className="stat-card" style={{ padding: 14 }}>
                  <div style={{ fontSize: '0.72rem', textTransform: 'uppercase', letterSpacing: '0.06em', color: 'var(--color-text-muted)', marginBottom: 4 }}>Starting Price</div>
                  <div style={{ fontSize: '1.2rem', fontWeight: 800 }}>{formatPrice(auction.starting_price, auction.currency)}</div>
                </div>
                <div className="stat-card" style={{ padding: 14, borderColor: 'var(--color-primary-muted)' }}>
                  <div style={{ fontSize: '0.72rem', textTransform: 'uppercase', letterSpacing: '0.06em', color: 'var(--color-text-muted)', marginBottom: 4 }}>Current Bid</div>
                  <div style={{ fontSize: '1.2rem', fontWeight: 800, color: 'var(--color-primary)' }}>{formatPrice(auction.current_price ?? auction.starting_price, auction.currency)}</div>
                </div>
              </div>

              {/* Stats row */}
              <div style={{ display: 'flex', gap: 16, marginBottom: 20, padding: '12px 0', borderTop: '1px solid var(--color-border)', borderBottom: '1px solid var(--color-border)' }}>
                <div style={{ textAlign: 'center', flex: 1 }}>
                  <div style={{ display: 'flex', justifyContent: 'center', marginBottom: 4, color: 'var(--color-primary)' }}><Gavel size={16} /></div>
                  <div style={{ fontWeight: 700 }}>{auction.bid_count ?? 0}</div>
                  <div style={{ fontSize: '0.72rem', color: 'var(--color-text-muted)' }}>Total Bids</div>
                </div>
                {endsAt && (
                  <div style={{ textAlign: 'center', flex: 1 }}>
                    <div style={{ display: 'flex', justifyContent: 'center', marginBottom: 4, color: isEnded ? 'var(--color-text-faint)' : 'var(--color-danger)' }}><Clock size={16} /></div>
                    <div style={{ fontWeight: 700, fontSize: '0.85rem' }}>{isEnded ? 'Ended' : formatDateTime(auction.end_time)}</div>
                    <div style={{ fontSize: '0.72rem', color: 'var(--color-text-muted)' }}>Ends At</div>
                  </div>
                )}
              </div>

              {/* Bid form */}
              {!isEnded && !isOwner && isAuthenticated() && needsIdentityToBid(auction) && (
                <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
                  <p>Only verified people can bid. Send your identity documents once, and bid after our staff approve them.</p>
                  <button className="btn btn-primary w-full btn-lg" onClick={() => navigate('/profile/verification')} id="verify-to-bid">
                    Verify your identity
                  </button>
                </div>
              )}
              {state === 'live' && !isOwner && isAuthenticated() && !needsIdentityToBid(auction) && (
                <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
                  <div className="form-group">
                    <label className="form-label">Your Bid (min: {formatPrice(minBid, auction.currency)})</label>
                    <div className="input-wrapper">
                      <TrendingUp className="input-icon" size={16} />
                      <input
                        type="number"
                        className="form-control"
                        placeholder={String(minBid)}
                        min={minBid}
                        step="0.01"
                        value={bidAmount}
                        onChange={(e) => setBidAmount(e.target.value)}
                        id="bid-amount"
                      />
                    </div>
                  </div>
                  <button
                    className="btn btn-primary w-full btn-lg"
                    disabled={!/^\d+(\.\d{1,2})?$/.test(bidAmount) || !Number.isFinite(Number(bidAmount)) || Number(bidAmount) < minBid || isPending}
                    onClick={() => placeBid()}
                    id="place-bid"
                  >
                    {isPending ? <><Loader2 size={16} style={{ animation: 'spin 0.7s linear infinite' }} /> Placing bid…</> : <><Gavel size={16} /> Place Bid</>}
                  </button>
                </div>
              )}

              {isEnded && (
                <div style={{ padding: 16, background: 'var(--color-surface-2)', borderRadius: 10, textAlign: 'center', color: 'var(--color-text-muted)' }}>
                  This auction has ended
                </div>
              )}

              {state === 'upcoming' && <p>Bidding starts {formatDateTime(auction.start_time)}.</p>}
              {isOwner && !isEnded && <p>Owners cannot bid on their own auction.</p>}
              {!isAuthenticated() && state === 'live' && (
                <button className="btn btn-primary w-full btn-lg" onClick={() => navigate('/auth/login')} id="login-to-bid">
                  Sign in to Bid
                </button>
              )}
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
