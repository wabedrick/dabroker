import { useInfiniteQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import { useNavigate } from 'react-router-dom';
import React from 'react';
import { Heart, MapPin, HeartOff } from 'lucide-react';
import { propertiesApi } from '@/api/properties';
import { formatPrice, formatLocation } from '@/lib/utils';
import toast from 'react-hot-toast';

export default function FavoritesPage() {
  const navigate = useNavigate();
  const qc = useQueryClient();

  const { data, isLoading, fetchNextPage, hasNextPage, isFetchingNextPage } = useInfiniteQuery({
    queryKey: ['favorites'],
    queryFn: ({ pageParam = 1 }) => propertiesApi.favoritesList().then((r) => r.data),
    getNextPageParam: (last) => last.meta.current_page < last.meta.last_page ? last.meta.current_page + 1 : undefined,
    initialPageParam: 1,
  });

  const { mutate: remove } = useMutation({
    mutationFn: (publicId: string) => propertiesApi.removeFavorite(publicId),
    onSuccess: () => { qc.invalidateQueries({ queryKey: ['favorites'] }); toast.success('Removed from favorites'); },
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
      <div className="container">
        <div style={{ padding: '24px 0 20px', display: 'flex', alignItems: 'center', gap: 10 }}>
          <Heart size={24} style={{ color: 'var(--color-danger)' }} />
          <h1 style={{ fontSize: '1.8rem' }}>Saved Properties</h1>
        </div>

        {isLoading ? (
          <div className="property-grid">{Array.from({ length: 6 }).map((_, i) => <div key={i} className="skeleton" style={{ height: 280, borderRadius: 14 }} />)}</div>
        ) : all.length === 0 ? (
          <div className="empty-state">
            <div className="empty-state-icon"><HeartOff size={32} /></div>
            <h3>No saved properties</h3>
            <p>Tap the heart icon on any property to save it here.</p>
            <button className="btn btn-primary" onClick={() => navigate('/')}>Browse Properties</button>
          </div>
        ) : (
          <div className="property-grid">
            {all.map((p) => {
              const thumb = p.gallery?.[0]?.thumbnail_url ?? p.gallery?.[0]?.preview_url ?? p.gallery?.[0]?.url;
              return (
                <div key={p.id} className="property-card" onClick={() => navigate(`/properties/${p.id}`)}>
                  <div className="property-card-image">
                    {thumb ? <img src={thumb} alt={p.title} loading="lazy" /> : <div style={{ width: '100%', height: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center', background: 'var(--color-surface-2)', fontSize: '3rem' }}>🏠</div>}
                    <div className="property-card-badge">
                      <span className={`badge ${p.category === 'rent' ? 'badge-info' : 'badge-primary'}`}>{p.category === 'rent' ? 'For Rent' : 'For Sale'}</span>
                    </div>
                    <button
                      className="property-card-fav active"
                      onClick={(e) => { e.stopPropagation(); remove(p.id); }}
                      aria-label="Remove favorite"
                    >
                      <Heart size={16} fill="currentColor" />
                    </button>
                  </div>
                  <div className="property-card-body">
                    <div className="property-card-price">{formatPrice(p.price, p.currency)}</div>
                    <div className="property-card-title">{p.title}</div>
                    {(p.city || p.state) && <div className="property-card-location"><MapPin size={13} />{formatLocation(p.city, p.state)}</div>}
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
