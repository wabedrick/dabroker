import { useInfiniteQuery, useMutation } from '@tanstack/react-query';
import { useNavigate } from 'react-router-dom';
import { Calendar, MapPin, CheckCircle, Clock, XCircle, AlertCircle } from 'lucide-react';
import { bookingsApi } from '@/api/bookings';
import { formatDate, formatPrice, getBookingStatusColor } from '@/lib/utils';
import type { Booking } from '@/types';
import React from 'react';

function BookingCard({ booking, onClick }: { booking: Booking; onClick: () => void }) {
  const nights = booking.nights ?? 0;
  const thumb = booking.room?.media?.[0]?.url;

  return (
    <div className="card card-hover" style={{ padding: 20, cursor: 'pointer', display: 'flex', gap: 16 }} onClick={onClick}>
      <div style={{ width: 80, height: 80, borderRadius: 10, background: 'var(--color-surface-2)', overflow: 'hidden', flexShrink: 0 }}>
        {thumb ? <img src={thumb} alt="" style={{ width: '100%', height: '100%', objectFit: 'cover' }} /> : <div style={{ width: '100%', height: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: '2rem' }}>🏨</div>}
      </div>
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', marginBottom: 6 }}>
          <div style={{ fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{booking.lodging?.title ?? 'Lodging'}</div>
          <span className={`badge ${getBookingStatusColor(booking.status)}`}>{booking.status}</span>
        </div>
        {booking.room && <div style={{ fontSize: '0.85rem', color: 'var(--color-text-muted)', marginBottom: 4 }}>Room: {booking.room.name}</div>}
        <div style={{ display: 'flex', gap: 16, fontSize: '0.82rem', color: 'var(--color-text-faint)' }}>
          <span><Calendar size={12} /> {formatDate(booking.check_in)} → {formatDate(booking.check_out)}</span>
          {nights > 0 && <span>{nights} night{nights !== 1 ? 's' : ''}</span>}
        </div>
        {booking.total_price != null && (
          <div style={{ fontWeight: 700, color: 'var(--color-primary)', marginTop: 4 }}>{formatPrice(booking.total_price, booking.currency)}</div>
        )}
      </div>
    </div>
  );
}

export default function BookingListPage() {
  const navigate = useNavigate();
  const [status, setStatus] = React.useState<string | undefined>(undefined);

  const { data, fetchNextPage, hasNextPage, isFetchingNextPage, isLoading } = useInfiniteQuery({
    queryKey: ['bookings', status],
    queryFn: ({ pageParam = 1 }) => bookingsApi.list({ page: pageParam as number, status }).then((r) => r.data),
    getNextPageParam: (last) => last.meta.current_page < last.meta.last_page ? last.meta.current_page + 1 : undefined,
    initialPageParam: 1,
  });

  const all = data?.pages.flatMap((p) => p.data) ?? [];
  const observerRef = React.useRef<HTMLDivElement>(null);

  React.useEffect(() => {
    const el = observerRef.current;
    if (!el) return;
    const obs = new IntersectionObserver(([e]) => { if (e.isIntersecting && hasNextPage && !isFetchingNextPage) fetchNextPage(); }, { threshold: 0.1 });
    obs.observe(el);
    return () => obs.disconnect();
  }, [hasNextPage, isFetchingNextPage, fetchNextPage]);

  return (
    <div className="page-content page-enter">
      <div className="container" style={{ maxWidth: 760 }}>
        <div style={{ padding: '24px 0 20px', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <h1 style={{ fontSize: '1.8rem' }}>My Bookings</h1>
        </div>

        {/* Status tabs */}
        <div className="tabs" style={{ marginBottom: 24 }}>
          {[undefined, 'pending', 'approved', 'completed', 'cancelled', 'rejected'].map((s) => (
            <button key={String(s)} className={`tab-btn${status === s ? ' active' : ''}`} onClick={() => setStatus(s)}>
              {s == null ? 'All' : s.charAt(0).toUpperCase() + s.slice(1)}
            </button>
          ))}
        </div>

        {isLoading ? (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
            {Array.from({ length: 4 }).map((_, i) => <div key={i} className="skeleton" style={{ height: 120, borderRadius: 12 }} />)}
          </div>
        ) : all.length === 0 ? (
          <div className="empty-state"><div style={{ fontSize: '3rem' }}>📅</div><h3>No bookings yet</h3><p>Book a lodging to see your reservations here.</p><button className="btn btn-primary" onClick={() => navigate('/lodgings')}>Browse Lodgings</button></div>
        ) : (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
            {all.map((b) => <BookingCard key={b.public_id} booking={b} onClick={() => navigate(`/bookings/${b.public_id}`)} />)}
          </div>
        )}

        <div ref={observerRef} style={{ height: 40 }}>
          {isFetchingNextPage && <div style={{ display: 'flex', justifyContent: 'center', padding: 16 }}><div className="spinner spinner-md" /></div>}
        </div>
      </div>
    </div>
  );
}
