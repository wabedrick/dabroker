import { amenityOptions as propertyAmenityOptions, cleanAmenities } from './propertyAmenities';
import React from 'react';
import { useInfiniteQuery, useMutation, useQueryClient, useQuery } from '@tanstack/react-query';
import { useNavigate } from 'react-router-dom';
import { Search, SlidersHorizontal, MapPin, Plus, Heart, HeartOff, Bed, Bath, Ruler, X, CheckCircle } from 'lucide-react';
import { propertiesApi } from '@/api/properties';
import { useAuthStore } from '@/store/authStore';
import type { Property, PropertyQueryParams } from '@/types';
import { formatArea, formatPrice, formatLocation, getPropertyTypeLabel, extractApiError } from '@/lib/utils';
import toast from 'react-hot-toast';

// ─── Skeleton ──────────────────────────────────────────────────────
function PropertyCardSkeleton() {
  return (
    <div className="property-card">
      <div className="skeleton" style={{ aspectRatio: '16/10' }} />
      <div style={{ padding: 16, display: 'flex', flexDirection: 'column', gap: 10 }}>
        <div className="skeleton" style={{ height: 22, width: '60%' }} />
        <div className="skeleton" style={{ height: 16, width: '80%' }} />
        <div className="skeleton" style={{ height: 14, width: '50%' }} />
      </div>
    </div>
  );
}

// ─── Property Card ─────────────────────────────────────────────────
function PropertyCard({ property, onTap, isComparing, onCompareToggle }: { property: Property; onTap: () => void; isComparing?: boolean; onCompareToggle?: (id: string) => void }) {
  const { isAuthenticated } = useAuthStore();
  const qc = useQueryClient();
  const [isFav, setIsFav] = React.useState(property.is_favorited ?? false);

  const { mutate: toggleFav } = useMutation({
    mutationFn: () =>
      isFav
        ? propertiesApi.removeFavorite(property.id).then((r) => r.data)
        : propertiesApi.addFavorite(property.id).then((r) => r.data),
    onMutate: () => setIsFav((v) => !v),
    onError: (err) => {
      setIsFav((v) => !v);
      toast.error(extractApiError(err));
    },
    onSuccess: () => qc.invalidateQueries({ queryKey: ['favorites'] }),
  });

  const thumb = property.gallery?.[0]?.thumbnail_url ?? property.gallery?.[0]?.preview_url ?? property.gallery?.[0]?.url;

  return (
    <div className="property-card" onClick={onTap}>
      <div className="property-card-image">
        {onCompareToggle && (
          <button
            className="property-card-compare-btn"
            style={{
              position: 'absolute', top: 12, left: 12, zIndex: 10,
              background: 'var(--color-surface)', border: 'none', borderRadius: '50%',
              width: 32, height: 32, display: 'flex', alignItems: 'center', justifyContent: 'center',
              cursor: 'pointer', boxShadow: '0 2px 4px rgba(0,0,0,0.2)',
            }}
            onClick={(e) => { e.stopPropagation(); onCompareToggle(property.id); }}
            title="Compare Property"
          >
            {isComparing ? (
              <CheckCircle size={20} fill="var(--color-primary)" color="#fff" />
            ) : (
              <div style={{ width: 18, height: 18, borderRadius: '50%', border: '2px solid var(--color-text-muted)' }} />
            )}
          </button>
        )}
        {thumb ? (
          <img src={thumb} alt={property.title} loading="lazy" />
        ) : (
          <div style={{ width: '100%', height: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center', background: 'var(--color-surface-2)', color: 'var(--color-text-faint)', fontSize: '2.5rem' }}>🏠</div>
        )}
        <div className="property-card-badge">
          {['Sponsored', 'Featured'].includes(String(property.metadata?.promotion_label)) && <span className="badge badge-warning">{String(property.metadata?.promotion_label)}</span>}
          {!['Sponsored', 'Featured'].includes(String(property.metadata?.promotion_label)) && property.metadata?.subscription_priority === true && <span className="badge badge-warning">Priority listing</span>}
          <span className={`badge ${property.category === 'rent' ? 'badge-info' : 'badge-primary'}`}>
            {property.category === 'rent' ? 'For Rent' : 'For Sale'}
          </span>
        </div>
        {isAuthenticated() && (
          <button
            className={`property-card-fav${isFav ? ' active' : ''}`}
            onClick={(e) => { e.stopPropagation(); toggleFav(); }}
            aria-label={isFav ? 'Remove favorite' : 'Add favorite'}
          >
            {isFav ? <Heart size={16} fill="currentColor" /> : <Heart size={16} />}
          </button>
        )}
      </div>
      <div className="property-card-body">
        <div className="property-card-price">{formatPrice(property.price, property.currency)}{property.category === 'rent' ? ' / month' : ''}</div>
        <div className="property-card-title">{property.title}</div>
        {(property.city || property.state) && (
          <div className="property-card-location">
            <MapPin size={13} />
            {formatLocation(property.city, property.state, property.country)}
          </div>
        )}
        <div className="property-card-meta">
          {property.metadata && typeof property.metadata.bedrooms === 'number' && (
            <span className="meta-item"><Bed size={13} /> {property.metadata.bedrooms} bd</span>
          )}
          {property.metadata && typeof property.metadata.bathrooms === 'number' && (
            <span className="meta-item"><Bath size={13} /> {property.metadata.bathrooms} ba</span>
          )}
          {property.size && (
            <span className="meta-item"><Ruler size={13} /> {formatArea(property.size)} {property.size_unit ?? 'sqft'}</span>
          )}
          <span className="meta-item" style={{ marginLeft: 'auto' }}>
            <span className="badge badge-muted">{getPropertyTypeLabel(property.type)}</span>
          </span>
        </div>
      </div>
    </div>
  );
}

// ─── Filters panel (modal) ─────────────────────────────────────────
function FiltersModal({ params, onApply, onClose }: {
  params: PropertyQueryParams;
  onApply: (p: PropertyQueryParams) => void;
  onClose: () => void;
}) {
  const [local, setLocal] = React.useState({ ...params });

  const amenityOptions = propertyAmenityOptions(local.type);

  const toggleAmenity = (a: string) => {
    const current = local.amenities ?? [];
    setLocal((p) => ({
      ...p,
      amenities: current.includes(a) ? current.filter((x) => x !== a) : [...current, a],
    }));
  };

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-content" style={{ maxWidth: 480 }} onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <h3 style={{ fontSize: '1.1rem' }}>Filters</h3>
          <button className="icon-btn" onClick={onClose} aria-label="Close filters"><X size={18} /></button>
        </div>
        <div className="modal-body" style={{ display: 'flex', flexDirection: 'column', gap: 20 }}>
          {/* Category */}
          <div>
            <div className="filter-label">Listing Type</div>
            <div style={{ display: 'flex', gap: 8 }}>
              {[undefined, 'rent', 'sale'].map((v) => (
                <button
                  key={String(v)}
                  className={`chip${local.category === v ? ' active' : ''}`}
                  onClick={() => setLocal((p) => ({ ...p, category: v }))}
                >
                  {v == null ? 'All' : v === 'rent' ? 'For Rent' : 'For Sale'}
                </button>
              ))}
            </div>
          </div>

          {/* Type */}
          <div>
            <div className="filter-label">Property Type</div>
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
              {['house', 'apartment', 'land', 'office', 'commercial', 'studio'].map((t) => (
                <button
                  key={t}
                  className={`chip${local.type === t ? ' active' : ''}`}
                  onClick={() => setLocal((p) => ({ ...p, type: local.type === t ? undefined : t }))}
                >
                  {getPropertyTypeLabel(t)}
                </button>
              ))}
            </div>
          </div>

          {/* Price */}
          <div>
            <div className="filter-label">Price Range</div>
            <div className="price-range-inputs">
              <div className="form-group">
                <label className="form-label">Min</label>
                <input
                  type="number"
                  className="form-control"
                  placeholder="0"
                  value={local.min_price ?? ''}
                  onChange={(e) => setLocal((p) => ({ ...p, min_price: e.target.value ? Number(e.target.value) : undefined }))}
                />
              </div>
              <div className="form-group">
                <label className="form-label">Max</label>
                <input
                  type="number"
                  className="form-control"
                  placeholder="Any"
                  value={local.max_price ?? ''}
                  onChange={(e) => setLocal((p) => ({ ...p, max_price: e.target.value ? Number(e.target.value) : undefined }))}
                />
              </div>
            </div>
          </div>

          {/* Amenities */}
          <div>
            <div className="filter-label">Amenities</div>
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
              {amenityOptions.map((a) => (
                <button
                  key={a}
                  className={`chip${(local.amenities ?? []).includes(a) ? ' active' : ''}`}
                  onClick={() => toggleAmenity(a)}
                >
                  {a}
                </button>
              ))}
            </div>
          </div>
        </div>
        <div className="modal-footer">
          <button
            className="btn btn-ghost"
            onClick={() => setLocal({ ...params, amenities: [], min_price: undefined, max_price: undefined, category: undefined, type: undefined })}
          >
            Clear all
          </button>
          <button className="btn btn-primary" onClick={() => { onApply({ ...local, amenities: cleanAmenities(local.type, local.amenities ?? []) }); onClose(); }}>
            Apply Filters
          </button>
        </div>
      </div>
    </div>
  );
}

// ─── Main Page ─────────────────────────────────────────────────────
export default function PropertyListPage() {
  const navigate = useNavigate();
  const { isAuthenticated, isOwner } = useAuthStore();
  const [params, setParams] = React.useState<PropertyQueryParams>({ per_page: 12 });
  const [search, setSearch] = React.useState('');
  const [showFilters, setShowFilters] = React.useState(false);
  const [compareList, setCompareList] = React.useState<string[]>([]);
  const { data: featured = [] } = useQuery({ queryKey: ['promoted-properties', params],
    queryFn: () => propertiesApi.promoted(params).then(r => r.data.data), staleTime: 60000 });
  const observerRef = React.useRef<HTMLDivElement>(null);

  const toggleCompare = (id: string) => {
    setCompareList(prev => {
      if (prev.includes(id)) return prev.filter(x => x !== id);
      if (prev.length >= 2) {
        toast.error('You can only compare up to 2 properties at once.');
        return prev;
      }
      return [...prev, id];
    });
  };

  const { data, fetchNextPage, hasNextPage, isFetchingNextPage, isLoading, isError, error } = useInfiniteQuery({
    queryKey: ['properties', params],
    queryFn: ({ pageParam = 1 }) =>
      propertiesApi.list({ ...params, page: pageParam as number }).then((r) => r.data),
    getNextPageParam: (last) =>
      last.meta.current_page < last.meta.last_page ? last.meta.current_page + 1 : undefined,
    initialPageParam: 1,
  });

  // Infinite scroll sentinel
  React.useEffect(() => {
    const el = observerRef.current;
    if (!el) return;
    const obs = new IntersectionObserver(
      ([entry]) => { if (entry.isIntersecting && hasNextPage && !isFetchingNextPage) fetchNextPage(); },
      { threshold: 0.1 },
    );
    obs.observe(el);
    return () => obs.disconnect();
  }, [hasNextPage, isFetchingNextPage, fetchNextPage]);

  const allProps = data?.pages.flatMap((p) => p.data) ?? [];

  function applySearch(e: React.FormEvent) {
    e.preventDefault();
    setParams((p) => ({ ...p, search: search.trim() || undefined, page: 1 }));
  }

  function applyCategory(cat?: string) {
    setParams((p) => ({ ...p, category: p.category === cat ? undefined : cat, page: 1 }));
  }

  return (
    <div className="page-content page-enter">
      <div className="container">
        {/* Hero search */}
        <div style={{ padding: '32px 0 24px' }}>
          <h1 style={{ fontSize: 'clamp(1.6rem, 4vw, 2.4rem)', marginBottom: 8 }}>
            Find Your <span style={{ color: 'var(--color-primary)' }}>Perfect Property</span>
          </h1>
          <p style={{ marginBottom: 24, color: 'var(--color-text-muted)' }}>
            Discover properties for sale and rent
          </p>

          {/* Search bar */}
          <form onSubmit={applySearch}>
            <div className="search-bar" style={{ maxWidth: 680 }}>
              <Search size={18} style={{ color: 'var(--color-text-faint)', flexShrink: 0 }} />
              <input
                id="property-search"
                placeholder="Search by city, address or keyword…"
                value={search}
                onChange={(e) => setSearch(e.target.value)}
              />
              {search && (
                <button type="button" className="icon-btn" style={{ width: 28, height: 28 }} onClick={() => { setSearch(''); setParams((p) => ({ ...p, search: undefined })); }}>
                  <X size={14} />
                </button>
              )}
              <button type="submit" className="btn btn-primary btn-sm" id="search-submit">Search</button>
            </div>
          </form>

          {/* Quick filters */}
          <div style={{ display: 'flex', gap: 8, marginTop: 16, flexWrap: 'wrap', alignItems: 'center' }}>
            <button className={`chip${!params.category ? ' active' : ''}`} onClick={() => applyCategory(undefined)}>All</button>
            <button className={`chip${params.category === 'rent' ? ' active' : ''}`} onClick={() => applyCategory('rent')}>🔑 For Rent</button>
            <button className={`chip${params.category === 'sale' ? ' active' : ''}`} onClick={() => applyCategory('sale')}>💰 For Sale</button>
            <button
              className={`chip${(params.amenities?.length ?? 0) > 0 ? ' active' : ''}`}
              onClick={() => setShowFilters(true)}
              id="open-filters"
            >
              <SlidersHorizontal size={14} />
              Filters
              {(params.amenities?.length ?? 0) > 0 && (
                <span className="badge badge-primary" style={{ padding: '1px 6px', fontSize: '0.7rem' }}>{params.amenities!.length}</span>
              )}
            </button>
            {isAuthenticated() && (
              <button className="chip" onClick={() => navigate('/profile?tab=location')}>
                <MapPin size={14} /> Near me
              </button>
            )}
            {isOwner() && (
              <button className="btn btn-primary btn-sm" style={{ marginLeft: 'auto' }} onClick={() => navigate('/properties/new')} id="add-property">
                <Plus size={15} /> List Property
              </button>
            )}
          </div>
        </div>

        {/* Results */}
        {featured.length > 0 && <section aria-label="Featured properties" style={{ marginBottom: 16 }}>
          <p>Featured properties · sponsored placements</p>
          <div style={{ display: 'flex', gap: 12, overflowX: 'auto' }}>{featured.map(property =>
            <button key={property.id} className="card" style={{ minWidth: 180, padding: 12, textAlign: 'left' }} onClick={() => navigate(`/properties/${property.id}`)}>
              <strong>{property.title}</strong><br />{property.city}
            </button>)}</div>
        </section>}
        {isLoading ? (
          <div className="property-grid">
            {Array.from({ length: 8 }).map((_, i) => <PropertyCardSkeleton key={i} />)}
          </div>
        ) : isError ? (
          <div className="empty-state">
            <div className="empty-state-icon" style={{ fontSize: '2rem' }}>⚠️</div>
            <h3>Failed to load properties</h3>
            <p>{extractApiError(error)}</p>
          </div>
        ) : allProps.length === 0 ? (
          <div className="empty-state">
            <div className="empty-state-icon" style={{ fontSize: '2.5rem' }}>🏠</div>
            <h3>No properties found</h3>
            <p>{params.search ? `No results for "${params.search}"` : 'Try adjusting your filters.'}</p>
            {params.category && (
              <button className="btn btn-ghost" onClick={() => setParams((p) => ({ ...p, category: undefined }))}>Clear filters</button>
            )}
          </div>
        ) : (
          <div className="property-grid">
            {allProps.map((p) => (
              <PropertyCard
                key={p.id}
                property={p}
                onTap={() => navigate(`/properties/${p.id}`)}
                isComparing={compareList.includes(p.id)}
                onCompareToggle={toggleCompare}
              />
            ))}
          </div>
        )}

        {/* Infinite scroll sentinel */}
        <div ref={observerRef} style={{ height: 40, marginTop: 16 }}>
          {isFetchingNextPage && (
            <div style={{ display: 'flex', justifyContent: 'center', padding: 24 }}>
              <div className="spinner spinner-md" />
            </div>
          )}
        </div>
      </div>

      {/* Filter modal */}
      {showFilters && (
        <FiltersModal
          params={params}
          onApply={(p) => setParams((prev) => ({ ...prev, ...p, page: 1 }))}
          onClose={() => setShowFilters(false)}
        />
      )}

      {/* Compare Floating Bar */}
      {compareList.length > 0 && (
        <div style={{
          position: 'fixed', bottom: 24, left: '50%', transform: 'translateX(-50%)',
          background: 'var(--color-surface)', padding: '12px 24px', borderRadius: 100,
          boxShadow: '0 8px 32px rgba(0,0,0,0.15)', display: 'flex', alignItems: 'center', gap: 16, zIndex: 100
        }}>
          <span style={{ fontWeight: 600 }}>{compareList.length} selected for comparison</span>
          <div style={{ display: 'flex', gap: 8 }}>
            <button className="btn btn-ghost btn-sm" onClick={() => setCompareList([])}>Clear</button>
            <button
              className="btn btn-primary btn-sm"
              disabled={compareList.length !== 2}
              onClick={() => navigate(`/properties/compare?id1=${compareList[0]}&id2=${compareList[1]}`)}
            >
              Compare
            </button>
          </div>
        </div>
      )}
    </div>
  );
}
