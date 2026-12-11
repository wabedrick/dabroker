import React from 'react';
import DeletionRequestButton from './DeletionRequestButton';
import { useInfiniteQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import { CheckCircle, XCircle, MapPin } from 'lucide-react';
import { adminApi } from '@/api/admin';
import { formatPrice, formatLocation, getPropertyTypeLabel } from '@/lib/utils';
import toast from 'react-hot-toast';

export default function AdminProperties() {
  const qc = useQueryClient();
  const [status, setStatus] = React.useState<string>('pending');
  const observerRef = React.useRef<HTMLDivElement>(null);

  const { data, fetchNextPage, hasNextPage, isFetchingNextPage, isLoading } = useInfiniteQuery({
    queryKey: ['admin-properties', status],
    queryFn: ({ pageParam = 1 }) => adminApi.listProperties({ page: pageParam as number, status }).then((r) => r.data),
    getNextPageParam: (last) => last.meta.current_page < last.meta.last_page ? last.meta.current_page + 1 : undefined,
    initialPageParam: 1,
  });

  React.useEffect(() => {
    const el = observerRef.current;
    if (!el) return;
    const obs = new IntersectionObserver(([e]) => { if (e.isIntersecting && hasNextPage && !isFetchingNextPage) fetchNextPage(); }, { threshold: 0.1 });
    obs.observe(el);
    return () => obs.disconnect();
  }, [hasNextPage, isFetchingNextPage, fetchNextPage]);

  const { mutate: approve } = useMutation({
    mutationFn: (id: string) => adminApi.approveProperty(id),
    onSuccess: () => { toast.success('Property approved'); qc.invalidateQueries({ queryKey: ['admin-properties'] }); },
    onError: () => toast.error('Failed'),
  });

  const { mutate: reject } = useMutation({
    mutationFn: (id: string) => adminApi.rejectProperty(id),
    onSuccess: () => { toast.success('Property rejected'); qc.invalidateQueries({ queryKey: ['admin-properties'] }); },
    onError: () => toast.error('Failed'),
  });

  const all = data?.pages.flatMap((p) => p.data) ?? [];

  return (
    <div className="page-content page-enter">
      <div className="container">
        <div style={{ padding: '16px 0 20px', display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
          <h2 style={{ fontSize: '1.4rem' }}>Properties</h2>
        </div>

        <div className="tabs" style={{ marginBottom: 24 }}>
          {['pending', 'approved', 'rejected', 'all'].map((s) => (
            <button key={s} className={`tab-btn${status === s ? ' active' : ''}`} onClick={() => setStatus(s)} style={{ textTransform: 'capitalize' }}>{s}</button>
          ))}
        </div>

        {isLoading ? (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
            {Array.from({ length: 5 }).map((_, i) => <div key={i} className="skeleton" style={{ height: 100, borderRadius: 12 }} />)}
          </div>
        ) : all.length === 0 ? (
          <div className="empty-state"><h3>No {status} properties</h3></div>
        ) : (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
            {all.map((property) => {
              const thumb = property.gallery?.[0]?.thumbnail_url ?? property.gallery?.[0]?.preview_url ?? property.gallery?.[0]?.url;
              return (
                <div key={property.id} className="card" style={{ padding: 16, display: 'flex', flexWrap: 'wrap', gap: 16, alignItems: 'center' }}>
                  <div style={{ width: 72, height: 72, borderRadius: 10, overflow: 'hidden', background: 'var(--color-surface-2)', flexShrink: 0 }}>
                    {thumb ? <img src={thumb} alt={property.title} style={{ width: '100%', height: '100%', objectFit: 'cover' }} /> : <div style={{ width: '100%', height: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: '1.8rem' }}>🏠</div>}
                  </div>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontWeight: 600, marginBottom: 3, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{property.title}</div>
                    <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap', fontSize: '0.82rem', color: 'var(--color-text-muted)' }}>
                      <span>{getPropertyTypeLabel(property.type)}</span>
                      {property.city && <span><MapPin size={12} /> {formatLocation(property.city, property.state)}</span>}
                      {property.price && <span style={{ fontWeight: 600, color: 'var(--color-primary)' }}>{formatPrice(property.price, property.currency)}</span>}
                    </div>
                    {property.owner && <div style={{ fontSize: '0.78rem', color: 'var(--color-text-faint)', marginTop: 3 }}>By {property.owner.name}</div>}
                  </div>
                  <span className={`badge ${property.status === 'approved' ? 'badge-success' : property.status === 'rejected' ? 'badge-danger' : 'badge-warning'}`}>
                    {property.status ?? 'pending'}
                  </span>
                  <DeletionRequestButton kind="property" targetKey={String(property.id)} label={property.title} />
                  {(property.status === 'pending' || !property.status) && (
                    <div style={{ display: 'flex', gap: 8, flexShrink: 0 }}>
                      <button className="btn btn-sm" style={{ background: 'var(--color-success)', color: '#fff' }} onClick={() => approve(property.id)} id={`approve-prop-${property.id}`}>
                        <CheckCircle size={14} /> Approve
                      </button>
                      <button className="btn btn-danger btn-sm" onClick={() => { if (confirm('Reject?')) reject(property.id); }} id={`reject-prop-${property.id}`}>
                        <XCircle size={14} /> Reject
                      </button>
                    </div>
                  )}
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
