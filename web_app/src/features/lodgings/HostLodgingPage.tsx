import { useInfiniteQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import { useNavigate } from 'react-router-dom';
import React from 'react';
import { Plus, Edit, Trash2, MapPin } from 'lucide-react';
import { lodgingsApi } from '@/api/lodgings';
import { formatPrice, formatLocation } from '@/lib/utils';
import toast from 'react-hot-toast';

export default function HostLodgingPage() {
  const navigate = useNavigate();
  const qc = useQueryClient();
  const observerRef = React.useRef<HTMLDivElement>(null);

  const { data, fetchNextPage, hasNextPage, isFetchingNextPage, isLoading, isError, refetch } = useInfiniteQuery({
    queryKey: ['host-lodgings'],
    queryFn: ({ pageParam = 1 }) => lodgingsApi.hostList({ page: pageParam as number }).then((r) => r.data),
    getNextPageParam: (last) => last.meta.current_page < last.meta.last_page ? last.meta.current_page + 1 : undefined,
    initialPageParam: 1,
  });

  const { mutate: remove } = useMutation({
    mutationFn: (id: string) => lodgingsApi.delete(id),
    onSuccess: () => { toast.success('Lodging deleted'); qc.invalidateQueries({ queryKey: ['host-lodgings'] }); },
    onError: () => toast.error('Failed to delete'),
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
      <div className="container" style={{ maxWidth: 800 }}>
        <div style={{ padding: '24px 0 20px', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <h1 style={{ fontSize: '1.8rem' }}>My Lodgings</h1>
          <button className="btn btn-primary" onClick={() => navigate('/host/lodgings/new')} id="new-lodging">
            <Plus size={16} /> New Lodging
          </button>
        </div>

        {isLoading ? (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
            {Array.from({ length: 4 }).map((_, i) => <div key={i} className="skeleton" style={{ height: 100, borderRadius: 12 }} />)}
          </div>
        ) : isError ? (
          <div role="alert">Could not load your lodgings. <button onClick={() => refetch()}>Retry</button></div>
        ) : all.length === 0 ? (
          <div className="empty-state">
            <div style={{ fontSize: '3rem' }}>🏨</div>
            <h3>No lodgings yet</h3>
            <p>List your hotel, hostel, or rental property to start getting bookings.</p>
            <button className="btn btn-primary" onClick={() => navigate('/host/lodgings/new')}>List a Lodging</button>
          </div>
        ) : (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
            {all.map((lodging) => {
              const thumb = lodging.media?.[0]?.url;
              return (
                <div key={lodging.slug} className="card" style={{ padding: 16, display: 'flex', gap: 14, alignItems: 'center' }}>
                  <div style={{ width: 80, height: 80, borderRadius: 10, overflow: 'hidden', background: 'var(--color-surface-2)', flexShrink: 0, cursor: 'pointer' }} onClick={() => navigate(`/host/lodgings/${lodging.id}/edit`)}>
                    {thumb ? <img src={thumb} alt={lodging.title} style={{ width: '100%', height: '100%', objectFit: 'cover' }} /> : <div style={{ width: '100%', height: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: '2rem' }}>🏨</div>}
                  </div>
                  <div style={{ flex: 1, minWidth: 0, cursor: 'pointer' }} onClick={() => navigate(`/host/lodgings/${lodging.id}/edit`)}>
                    <div style={{ fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', marginBottom: 4 }}>{lodging.title}</div>
                    <div style={{ display: 'flex', gap: 10, fontSize: '0.82rem', color: 'var(--color-text-muted)', flexWrap: 'wrap' }}>
                      {lodging.city && <span><MapPin size={12} /> {formatLocation(lodging.city, lodging.state)}</span>}
                      {lodging.price_per_night != null && <span style={{ fontWeight: 600, color: 'var(--color-primary)' }}>{formatPrice(lodging.price_per_night, lodging.currency)}/night</span>}
                    </div>
                  </div>
                  <div style={{ display: 'flex', flexDirection: 'column', gap: 6, flexShrink: 0, alignItems: 'flex-end' }}>
                    <span className={`badge ${lodging.status === 'approved' ? 'badge-success' : lodging.status === 'rejected' ? 'badge-danger' : 'badge-warning'}`}>
                      {lodging.status ?? 'pending'}
                    </span>
                    <div style={{ display: 'flex', gap: 6 }}>
                      <button className="icon-btn" onClick={() => navigate(`/host/lodgings/${lodging.id}/edit`)} title="Edit" aria-label="Edit"><Edit size={16} /></button>
                      <button className="icon-btn" style={{ color: 'var(--color-danger)' }} onClick={() => { if (confirm('Delete this lodging?')) remove(String(lodging.id)); }} title="Delete" aria-label="Delete"><Trash2 size={16} /></button>
                    </div>
                  </div>
                </div>
              );
            })}
          </div>
        )}

        <div ref={observerRef} style={{ height: 40 }}>
          {isFetchingNextPage && <div style={{ display: 'flex', justifyContent: 'center', padding: 16 }}><div className="spinner spinner-md" /></div>}
        </div>
      </div>
    </div>
  );
}
