import { requestReason } from '@/features/bookings/bookingReason';
import React from 'react';
import { useInfiniteQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import { useNavigate } from 'react-router-dom';
import { Calendar, CheckCircle, XCircle, Users } from 'lucide-react';
import { bookingsApi } from '@/api/bookings';
import { formatDate, formatPrice, getBookingStatusColor } from '@/lib/utils';
import toast from 'react-hot-toast';

export default function HostBookingPage() {
  const navigate = useNavigate();
  const qc = useQueryClient();
  const [status, setStatus] = React.useState<string | undefined>(undefined);

  const { data, fetchNextPage, hasNextPage, isFetchingNextPage, isLoading } = useInfiniteQuery({
    queryKey: ['host-bookings', status],
    queryFn: ({ pageParam = 1 }) => bookingsApi.hostList({ page: pageParam as number, status }).then((r) => r.data),
    getNextPageParam: (last) => last.meta.current_page < last.meta.last_page ? last.meta.current_page + 1 : undefined,
    initialPageParam: 1,
  });

  const { mutate: approve } = useMutation({
    mutationFn: (id: string) => bookingsApi.approve(id).then((r) => r.data),
    onSuccess: () => { toast.success('Booking approved!'); qc.invalidateQueries({ queryKey: ['host-bookings'] }); },
    onError: () => toast.error('Failed to approve'),
  });

  const { mutate: reject } = useMutation({
    mutationFn: bookingsApi.reject,
    onSuccess: () => { toast.success('Booking rejected.'); qc.invalidateQueries({ queryKey: ['host-bookings'] }); },
    onError: () => toast.error('Failed to reject'),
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
      <div className="container" style={{ maxWidth: 800 }}>
        <div style={{ padding: '24px 0 20px' }}>
          <h1 style={{ fontSize: '1.8rem' }}>Guest Reservations</h1>
          <p style={{ color: 'var(--color-text-muted)' }}>Manage booking requests for your lodgings</p>
        </div>

        <div className="tabs" style={{ marginBottom: 24 }}>
          {[undefined, 'pending', 'approved', 'completed', 'rejected'].map((s) => (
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
          <div className="empty-state">
            <div style={{ fontSize: '3rem' }}>📋</div>
            <h3>No reservations</h3>
            <p>Booking requests from guests will appear here.</p>
          </div>
        ) : (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
            {all.map((booking) => (
              <div key={booking.public_id} className="card" style={{ padding: 20 }}>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', marginBottom: 12 }}>
                  <div>
                    <div style={{ fontWeight: 600, marginBottom: 4 }}>{booking.guest?.name ?? 'Guest'}</div>
                    <div style={{ fontSize: '0.82rem', color: 'var(--color-text-muted)' }}>
                      {booking.lodging?.title} {booking.room ? `· ${booking.room.name}` : ''}
                    </div>
                  </div>
                  <span className={`badge ${getBookingStatusColor(booking.status)}`}>{booking.status}</span>
                </div>

                <div style={{ display: 'flex', gap: 16, fontSize: '0.82rem', color: 'var(--color-text-faint)', marginBottom: 14, flexWrap: 'wrap' }}>
                  <span><Calendar size={12} /> {formatDate(booking.check_in)} → {formatDate(booking.check_out)}</span>
                  <span><Users size={12} /> {booking.guests ?? 1} guest{(booking.guests ?? 1) !== 1 ? 's' : ''}</span>
                  {booking.total_price != null && <span style={{ fontWeight: 600, color: 'var(--color-primary)' }}>{formatPrice(booking.total_price, booking.currency)}</span>}
                </div>

                {booking.status === 'pending' && (
                  <div style={{ display: 'flex', gap: 8 }}>
                    <button className="btn btn-sm" style={{ background: 'var(--color-success)', color: '#fff', flex: 1 }} onClick={() => approve(booking.public_id)} id={`approve-${booking.public_id}`}>
                      <CheckCircle size={14} /> Approve
                    </button>
                    <button className="btn btn-danger btn-sm" style={{ flex: 1 }} onClick={() => {
                      const reason = requestReason('decline');
                      if (reason) reject({ publicId: booking.public_id, reason });
                    }} id={`reject-${booking.public_id}`}>
                      <XCircle size={14} /> Reject
                    </button>
                  </div>
                )}
              </div>
            ))}
          </div>
        )}

        <div ref={observerRef} style={{ height: 40 }}>
          {isFetchingNextPage && <div style={{ display: 'flex', justifyContent: 'center', padding: 16 }}><div className="spinner spinner-md" /></div>}
        </div>
      </div>
    </div>
  );
}
