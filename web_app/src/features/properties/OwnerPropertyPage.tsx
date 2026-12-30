import { useInfiniteQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import { useNavigate } from 'react-router-dom';
import React from 'react';
import { Plus, Edit, Trash2, MapPin, Megaphone } from 'lucide-react';
import { propertiesApi } from '@/api/properties';
import { useFeatures } from '@/lib/features';
import { formatPrice, formatLocation } from '@/lib/utils';
import toast from 'react-hot-toast';

export default function OwnerPropertyPage() {
  const navigate = useNavigate();
  const qc = useQueryClient();
  const promotions = useFeatures().digital_purchases;
  const observerRef = React.useRef<HTMLDivElement>(null);

  const { data, fetchNextPage, hasNextPage, isFetchingNextPage, isLoading } = useInfiniteQuery({
    queryKey: ['owner-properties'],
    queryFn: ({ pageParam = 1 }) => propertiesApi.ownerList({ page: pageParam as number }).then((r) => r.data),
    getNextPageParam: (last) => last.meta.current_page < last.meta.last_page ? last.meta.current_page + 1 : undefined,
    initialPageParam: 1,
  });

  const { mutate: remove } = useMutation({
    mutationFn: (id: string) => propertiesApi.delete(id),
    onSuccess: () => { toast.success('Property deleted'); qc.invalidateQueries({ queryKey: ['owner-properties'] }); },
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
          <h1 style={{ fontSize: '1.8rem' }}>My Properties</h1>
          <button className="btn btn-primary" onClick={() => navigate('/properties/new')} id="new-property">
            <Plus size={16} /> New Property
          </button>
        </div>

        {isLoading ? (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
            {Array.from({ length: 4 }).map((_, i) => <div key={i} className="skeleton" style={{ height: 100, borderRadius: 12 }} />)}
          </div>
        ) : all.length === 0 ? (
          <div className="empty-state">
            <div style={{ fontSize: '3rem' }}>🏠</div>
            <h3>No properties yet</h3>
            <p>List your first property to attract buyers and renters.</p>
            <button className="btn btn-primary" onClick={() => navigate('/properties/new')}>List a Property</button>
          </div>
        ) : (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
            {all.map((property) => {
              const thumb = property.gallery?.[0]?.thumbnail_url ?? property.gallery?.[0]?.preview_url ?? property.gallery?.[0]?.url;
              return (
                <div key={property.id} className="card" style={{ padding: 16, display: 'flex', gap: 14, alignItems: 'center' }}>
                  <div style={{ width: 80, height: 80, borderRadius: 10, overflow: 'hidden', background: 'var(--color-surface-2)', flexShrink: 0, cursor: 'pointer' }} onClick={() => navigate(`/properties/${property.id}`)}>
                    {thumb ? <img src={thumb} alt={property.title} style={{ width: '100%', height: '100%', objectFit: 'cover' }} /> : <div style={{ width: '100%', height: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: '2rem' }}>🏠</div>}
                  </div>
                  <div style={{ flex: 1, minWidth: 0, cursor: 'pointer' }} onClick={() => navigate(`/properties/${property.id}`)}>
                    <div style={{ fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', marginBottom: 4 }}>{property.title}</div>
                    <div style={{ display: 'flex', gap: 10, fontSize: '0.82rem', color: 'var(--color-text-muted)', flexWrap: 'wrap' }}>
                      {property.city && <span><MapPin size={12} /> {formatLocation(property.city, property.state)}</span>}
                      {property.price && <span style={{ fontWeight: 600, color: 'var(--color-primary)' }}>{formatPrice(property.price, property.currency)}{property.category === 'rent' ? ' / month' : ''}</span>}
                    </div>
                  </div>
                  <div style={{ display: 'flex', flexDirection: 'column', gap: 6, flexShrink: 0, alignItems: 'flex-end' }}>
                    <span className={`badge ${property.status === 'approved' ? 'badge-success' : property.status === 'rejected' ? 'badge-danger' : 'badge-warning'}`}>
                      {property.status ?? property.approval_status ?? 'pending'}
                    </span>
                    <div style={{ display: 'flex', gap: 6 }}>
                      {promotions && property.status === 'approved' && property.is_available && <button className="icon-btn" onClick={() => navigate(`/owner/properties/${property.id}/promote`)} title="Promote property" aria-label="Promote property"><Megaphone size={16} /></button>}
                      <button className="icon-btn" onClick={() => navigate(`/properties/${property.id}/edit`)} title="Edit" aria-label="Edit"><Edit size={16} /></button>
                      <button className="icon-btn" style={{ color: 'var(--color-danger)' }} onClick={() => { if (confirm('Delete this property?')) remove(property.id); }} title="Delete" aria-label="Delete"><Trash2 size={16} /></button>
                    </div>
                  </div>
                </div>
              );
            })}
          </div>
        )}

        <button className="btn btn-secondary" onClick={() => navigate('/profile/verification')}>Owner verification</button>

        <div ref={observerRef} style={{ height: 40 }}>
          {isFetchingNextPage && <div style={{ display: 'flex', justifyContent: 'center', padding: 16 }}><div className="spinner spinner-md" /></div>}
        </div>
      </div>
    </div>
  );
}
