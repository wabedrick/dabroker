import React from 'react';
import { useInfiniteQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import { useNavigate } from 'react-router-dom';
import { Search, SlidersHorizontal, MapPin, Star, X, Wifi, Coffee, Car, Waves, Heart, Zap, Award, Camera, Users, ChevronLeft, ChevronRight } from 'lucide-react';
import { lodgingsApi } from '@/api/lodgings';
import { useAuthStore } from '@/store/authStore';
import type { Lodging, LodgingQueryParams } from '@/types';
import { formatPrice, formatLocation, getLodgingTypeLabel, extractApiError } from '@/lib/utils';
import toast from 'react-hot-toast';

// ─── Category Tab Data ─────────────────────────────────────────────
const LODGING_TYPES = [
  { id: 'hotel',       label: 'Hotels',      icon: '🏨' },
  { id: 'hostel',      label: 'Hostels',     icon: '🛏️' },
  { id: 'resort',      label: 'Resorts',     icon: '🌴' },
  { id: 'lodge',       label: 'Lodges',      icon: '🏕️' },
  { id: 'apartment',   label: 'Apartments',  icon: '🏢' },
  { id: 'villa',       label: 'Villas',      icon: '🏡' },
  { id: 'guest_house', label: 'Guesthouses', icon: '🏠' },
  { id: 'campsite',    label: 'Camping',     icon: '⛺' },
  { id: 'bnb',         label: 'B&B',         icon: '☕' },
];

// ─── Inline Mini Calendar ─────────────────────────────────────────
const DAYS = ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'];
const MONTHS = ['January','February','March','April','May','June','July','August','September','October','November','December'];

function MiniCalendar({
  checkIn, checkOut, onSelect, onClose,
}: { checkIn: string; checkOut: string; onSelect: (d: string) => void; onClose: () => void }) {
  const today = new Date(); today.setHours(0,0,0,0);
  const [viewYear, setViewYear] = React.useState(today.getFullYear());
  const [viewMonth, setViewMonth] = React.useState(today.getMonth());

  const firstDay = new Date(viewYear, viewMonth, 1).getDay();
  const daysInMonth = new Date(viewYear, viewMonth + 1, 0).getDate();
  const cells: (number | null)[] = [...Array(firstDay).fill(null), ...Array.from({length: daysInMonth}, (_, i) => i + 1)];

  const fmtDate = (y: number, m: number, d: number) =>
    `${y}-${String(m+1).padStart(2,'0')}-${String(d).padStart(2,'0')}`;

  const prev = () => { if (viewMonth === 0) { setViewMonth(11); setViewYear(v => v-1); } else setViewMonth(m => m-1); };
  const next = () => { if (viewMonth === 11) { setViewMonth(0); setViewYear(v => v+1); } else setViewMonth(m => m+1); };

  // click-outside
  const ref = React.useRef<HTMLDivElement>(null);
  React.useEffect(() => {
    const h = (e: MouseEvent) => { if (ref.current && !ref.current.contains(e.target as Node)) onClose(); };
    document.addEventListener('mousedown', h);
    return () => document.removeEventListener('mousedown', h);
  }, [onClose]);

  return (
    <div className="mini-calendar" ref={ref} onClick={e => e.stopPropagation()}>
      <div className="mini-calendar-month">
        <div className="mini-calendar-month-header">
          <button className="mini-calendar-nav-btn" onClick={prev}><ChevronLeft size={14} /></button>
          <span className="mini-calendar-month-label">{MONTHS[viewMonth]} {viewYear}</span>
          <button className="mini-calendar-nav-btn" onClick={next}><ChevronRight size={14} /></button>
        </div>
        <div className="mini-calendar-grid">
          {DAYS.map(d => <div key={d} className="mini-cal-day-label">{d}</div>)}
          {cells.map((day, i) => {
            if (!day) return <div key={i} />;
            const dateStr = fmtDate(viewYear, viewMonth, day);
            const dateObj = new Date(viewYear, viewMonth, day);
            const isDisabled = dateObj < today;
            const isToday = dateObj.getTime() === today.getTime();
            const isStart = dateStr === checkIn;
            const isEnd = dateStr === checkOut;
            const isInRange = checkIn && checkOut && dateStr > checkIn && dateStr < checkOut;
            let cls = 'mini-cal-day';
            if (isDisabled) cls += ' disabled';
            if (isToday) cls += ' today';
            if (isStart) cls += ' selected range-start';
            if (isEnd) cls += ' selected range-end';
            if (isInRange) cls += ' in-range';
            return (
              <div key={i} className={cls} onClick={() => !isDisabled && onSelect(dateStr)}>{day}</div>
            );
          })}
        </div>
      </div>
    </div>
  );
}

// ─── Guest Counter Popover ─────────────────────────────────────────
function GuestCounter({ guests, onChange, onClose }: { guests: number; onChange: (n: number) => void; onClose: () => void }) {
  const ref = React.useRef<HTMLDivElement>(null);
  React.useEffect(() => {
    const h = (e: MouseEvent) => { if (ref.current && !ref.current.contains(e.target as Node)) onClose(); };
    document.addEventListener('mousedown', h);
    return () => document.removeEventListener('mousedown', h);
  }, [onClose]);
  return (
    <div className="guest-counter-pop" ref={ref} onClick={e => e.stopPropagation()}>
      <div className="guest-counter-row">
        <div className="guest-counter-info">
          <strong>Adults</strong>
          <small>Ages 13 or above</small>
        </div>
        <div className="guest-counter-controls">
          <button className="guest-stepper-btn" disabled={guests <= 1} onClick={() => onChange(Math.max(1, guests - 1))}>−</button>
          <span className="guest-stepper-val">{guests}</span>
          <button className="guest-stepper-btn" disabled={guests >= 20} onClick={() => onChange(Math.min(20, guests + 1))}>+</button>
        </div>
      </div>
    </div>
  );
}

// ─── Lodging Card ─────────────────────────────────────────────────
function LodgingCard({ lodging, onClick }: { lodging: Lodging; onClick: () => void }) {
  const { isAuthenticated } = useAuthStore();
  const [isFav, setIsFav] = React.useState(false);
  const mediaCount = lodging.media?.length ?? 0;
  const thumb = lodging.media?.[0]?.thumb_url ?? lodging.media?.[0]?.url;

  const toggleFav = (e: React.MouseEvent) => {
    e.stopPropagation();
    if (!isAuthenticated()) { toast.error('Sign in to save to your wishlist'); return; }
    setIsFav(v => !v);
    toast.success(isFav ? 'Removed from wishlist' : 'Saved to wishlist');
  };

  return (
    <div className="lodging-card-wrap" onClick={onClick}>
      <div className="lodging-card-image">
        {thumb
          ? <img src={thumb} alt={lodging.title} loading="lazy" />
          : <div style={{ width: '100%', height: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center', background: 'var(--color-surface-2)', fontSize: '3rem' }}>{LODGING_TYPES.find(t => t.id === lodging.type)?.icon ?? '🏨'}</div>
        }

        {/* Favorite button */}
        <button className={`lodging-fav-btn${isFav ? ' active' : ''}`} onClick={toggleFav} aria-label={isFav ? 'Remove from wishlist' : 'Save to wishlist'}>
          <Heart size={16} fill={isFav ? 'currentColor' : 'none'} />
        </button>

        {/* Photo count */}
        {mediaCount > 1 && (
          <div className="photo-count-badge"><Camera size={11} /> {mediaCount}</div>
        )}

        {/* Superhost badge */}
        {(lodging as any).host?.is_superhost && (
          <div className="superhost-card-badge"><Award size={10} /> Superhost</div>
        )}
      </div>

      <div className="lodging-card-body">
        <div className="lodging-card-row1">
          <div className="lodging-card-title">{lodging.title}</div>
          {lodging.average_rating != null && (
            <div className="lodging-card-rating">
              <Star size={12} fill="currentColor" /> {lodging.average_rating.toFixed(2)}
            </div>
          )}
        </div>
        {(lodging.city || lodging.state) && (
          <div className="lodging-card-location">{formatLocation(lodging.city, lodging.state, lodging.country)}</div>
        )}
        <div className="lodging-card-price">
          <strong>{formatPrice(lodging.price_per_night, lodging.currency)}</strong>
          <span style={{ fontWeight: 400, color: 'var(--color-text-muted)' }}> / night</span>
        </div>
      </div>
    </div>
  );
}

// ─── Filters Modal ─────────────────────────────────────────────────
function LodgingFiltersModal({ params, onApply, onClose }: { params: LodgingQueryParams; onApply: (p: LodgingQueryParams) => void; onClose: () => void }) {
  const [local, setLocal] = React.useState({ ...params });
  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-content" style={{ maxWidth: 460 }} onClick={e => e.stopPropagation()}>
        <div className="modal-header">
          <h3 style={{ fontSize: '1.1rem' }}>Filters</h3>
          <button className="icon-btn" onClick={onClose}><X size={18} /></button>
        </div>
        <div className="modal-body" style={{ display: 'flex', flexDirection: 'column', gap: 20 }}>
          <div>
            <div className="filter-label">Price per night</div>
            <div className="price-range-inputs">
              <div className="form-group"><label className="form-label">Min</label><input type="number" className="form-control" placeholder="$0" value={local.min_price ?? ''} onChange={e => setLocal(p => ({ ...p, min_price: e.target.value ? Number(e.target.value) : undefined }))} /></div>
              <div className="form-group"><label className="form-label">Max</label><input type="number" className="form-control" placeholder="Any" value={local.max_price ?? ''} onChange={e => setLocal(p => ({ ...p, max_price: e.target.value ? Number(e.target.value) : undefined }))} /></div>
            </div>
          </div>
          <div>
            <div className="filter-label">Location</div>
            <div className="input-wrapper">
              <MapPin className="input-icon" size={16} />
              <input className="form-control" placeholder="City or area" value={local.city ?? ''} onChange={e => setLocal(p => ({ ...p, city: e.target.value || undefined }))} />
            </div>
          </div>
        </div>
        <div className="modal-footer">
          <button className="btn btn-ghost" onClick={() => setLocal({})}>Clear all</button>
          <button className="btn btn-primary" onClick={() => { onApply(local); onClose(); }}>Apply Filters</button>
        </div>
      </div>
    </div>
  );
}

// ─── Main Page ────────────────────────────────────────────────────
export default function LodgingListPage() {
  const navigate = useNavigate();
  const { isHost } = useAuthStore();

  // Search state — 3 parts
  const [where, setWhere] = React.useState('');
  const [checkIn, setCheckIn] = React.useState('');
  const [checkOut, setCheckOut] = React.useState('');
  const [guests, setGuests] = React.useState(1);
  const [showCal, setShowCal] = React.useState<'checkin' | 'checkout' | null>(null);
  const [showGuestPop, setShowGuestPop] = React.useState(false);

  const [params, setParams] = React.useState<LodgingQueryParams>({ per_page: 12 });
  const [showFilters, setShowFilters] = React.useState(false);
  const observerRef = React.useRef<HTMLDivElement>(null);

  const { data, fetchNextPage, hasNextPage, isFetchingNextPage, isLoading, isError } = useInfiniteQuery({
    queryKey: ['lodgings', params],
    queryFn: ({ pageParam = 1 }) => lodgingsApi.list({ ...params, page: pageParam as number }).then(r => r.data),
    getNextPageParam: last => last.meta.current_page < last.meta.last_page ? last.meta.current_page + 1 : undefined,
    initialPageParam: 1,
  });

  React.useEffect(() => {
    const el = observerRef.current;
    if (!el) return;
    const obs = new IntersectionObserver(([e]) => { if (e.isIntersecting && hasNextPage && !isFetchingNextPage) fetchNextPage(); }, { threshold: 0.1 });
    obs.observe(el);
    return () => obs.disconnect();
  }, [hasNextPage, isFetchingNextPage, fetchNextPage]);

  const handleCalSelect = (date: string) => {
    if (showCal === 'checkin') {
      setCheckIn(date);
      if (checkOut && date >= checkOut) setCheckOut('');
      setShowCal('checkout');
    } else {
      if (date > checkIn) { setCheckOut(date); setShowCal(null); }
      else { setCheckIn(date); setCheckOut(''); }
    }
  };

  const handleSearch = () => {
    setParams(p => ({
      ...p,
      city: where.trim() || undefined,
      check_in: checkIn || undefined,
      check_out: checkOut || undefined,
      guests: guests > 1 ? guests : undefined,
    }));
  };

  const formatDateShort = (d: string) => {
    if (!d) return '';
    const dt = new Date(d + 'T00:00:00');
    return dt.toLocaleDateString('en', { month: 'short', day: 'numeric' });
  };

  const allLodgings = data?.pages.flatMap(p => p.data) ?? [];
  const total = data?.pages[0]?.meta.total ?? 0;

  const activeType = params.type;

  return (
    <div className="page-content page-enter">
      {/* ── Hero Search ── */}
      <div className="container">
        <div className="hero-search-wrapper">
          <h1 className="hero-search-headline">
            Find your perfect <span style={{ color: 'var(--color-primary)' }}>place to stay</span>
          </h1>
          <p className="hero-search-sub">
            {total > 0 ? `${total.toLocaleString()} places across Uganda and beyond` : 'Hotels, villas, resorts and more'}
          </p>

          <div className="airbnb-search-bar">
            {/* Where */}
            <div className="airbnb-search-segment" onClick={() => { setShowCal(null); setShowGuestPop(false); }}>
              <span className="airbnb-segment-label">Where</span>
              <input
                className="airbnb-segment-input"
                placeholder="Search destinations"
                value={where}
                onChange={e => setWhere(e.target.value)}
                onKeyDown={e => { if (e.key === 'Enter') handleSearch(); }}
              />
            </div>

            {/* Check-in */}
            <div className="airbnb-search-segment" style={{ position: 'relative' }} onClick={() => { setShowCal(showCal === 'checkin' ? null : 'checkin'); setShowGuestPop(false); }}>
              <span className="airbnb-segment-label">Check in</span>
              <span className={`airbnb-segment-value${checkIn ? ' filled' : ''}`}>
                {checkIn ? formatDateShort(checkIn) : 'Add dates'}
              </span>
              {showCal === 'checkin' && (
                <MiniCalendar checkIn={checkIn} checkOut={checkOut} onSelect={handleCalSelect} onClose={() => setShowCal(null)} />
              )}
            </div>

            {/* Check-out */}
            <div className="airbnb-search-segment" style={{ position: 'relative' }} onClick={() => { setShowCal(showCal === 'checkout' ? null : 'checkout'); setShowGuestPop(false); }}>
              <span className="airbnb-segment-label">Check out</span>
              <span className={`airbnb-segment-value${checkOut ? ' filled' : ''}`}>
                {checkOut ? formatDateShort(checkOut) : 'Add dates'}
              </span>
              {showCal === 'checkout' && (
                <MiniCalendar checkIn={checkIn} checkOut={checkOut} onSelect={handleCalSelect} onClose={() => setShowCal(null)} />
              )}
            </div>

            {/* Who */}
            <div className="airbnb-search-segment" style={{ position: 'relative' }} onClick={() => { setShowGuestPop(v => !v); setShowCal(null); }}>
              <span className="airbnb-segment-label">Who</span>
              <span className={`airbnb-segment-value${guests > 1 ? ' filled' : ''}`}>
                {guests > 1 ? `${guests} guests` : 'Add guests'}
              </span>
              {showGuestPop && <GuestCounter guests={guests} onChange={setGuests} onClose={() => setShowGuestPop(false)} />}
            </div>

            <button className="airbnb-search-btn" onClick={handleSearch} id="lodging-search">
              <Search size={16} /> Search
            </button>
          </div>

          {/* Clear dates */}
          {(checkIn || checkOut || where) && (
            <button
              className="btn btn-ghost btn-sm"
              style={{ marginTop: 12 }}
              onClick={() => { setWhere(''); setCheckIn(''); setCheckOut(''); setGuests(1); setParams({ per_page: 12 }); }}
            >
              <X size={13} /> Clear search
            </button>
          )}
        </div>
      </div>

      {/* ── Sticky Category Tabs ── */}
      <div className="category-tabs-sticky">
        <div className="container">
          <div className="category-tabs-inner">
            <button
              className={`category-tab${!activeType ? ' active' : ''}`}
              onClick={() => setParams(p => ({ ...p, type: undefined }))}
            >
              <span className="category-tab-icon">🌐</span>
              All
            </button>
            {LODGING_TYPES.map(t => (
              <button
                key={t.id}
                className={`category-tab${activeType === t.id ? ' active' : ''}`}
                onClick={() => setParams(p => ({ ...p, type: p.type === t.id ? undefined : t.id as any }))}
              >
                <span className="category-tab-icon">{t.icon}</span>
                {t.label}
              </button>
            ))}
            <button className="category-tab" onClick={() => setShowFilters(true)} id="lodging-filters">
              <span className="category-tab-icon"><SlidersHorizontal size={20} /></span>
              Filters
            </button>
            {isHost() && (
              <button className="btn btn-primary btn-sm" style={{ alignSelf: 'center', marginLeft: 12, flexShrink: 0 }} onClick={() => navigate('/host/lodgings')} id="host-lodgings">
                My Lodgings
              </button>
            )}
          </div>
        </div>
      </div>

      {/* ── Results ── */}
      <div className="container">
        {isLoading ? (
          <div className="property-grid">
            {Array.from({ length: 8 }).map((_, i) => (
              <div key={i} className="lodging-card-wrap">
                <div className="skeleton" style={{ aspectRatio: '4/3', borderRadius: 'var(--radius-lg) var(--radius-lg) 0 0' }} />
                <div style={{ padding: 14, display: 'flex', flexDirection: 'column', gap: 8 }}>
                  <div className="skeleton" style={{ height: 14, width: '75%' }} />
                  <div className="skeleton" style={{ height: 12, width: '55%' }} />
                  <div className="skeleton" style={{ height: 14, width: '40%' }} />
                </div>
              </div>
            ))}
          </div>
        ) : isError ? (
          <div className="empty-state">
            <div style={{ fontSize: '3rem' }}>⚠️</div>
            <h3>Couldn't load lodgings</h3>
            <p>Check your connection and try again.</p>
          </div>
        ) : allLodgings.length === 0 ? (
          <div className="empty-state">
            <div style={{ fontSize: '3rem' }}>🏨</div>
            <h3>No lodgings found</h3>
            <p>Try different dates, fewer guests, or clear the search.</p>
          </div>
        ) : (
          <>
            <p style={{ fontSize: '0.85rem', color: 'var(--color-text-muted)', marginBottom: 16 }}>
              {total.toLocaleString()} stay{total !== 1 ? 's' : ''} found
            </p>
            <div className="property-grid">
              {allLodgings.map(l => (
                <LodgingCard key={l.slug} lodging={l} onClick={() => navigate(`/lodgings/${l.slug}`)} />
              ))}
            </div>
          </>
        )}

        <div ref={observerRef} style={{ height: 40 }}>
          {isFetchingNextPage && (
            <div style={{ display: 'flex', justifyContent: 'center', padding: 24 }}>
              <div className="spinner spinner-md" />
            </div>
          )}
        </div>
      </div>

      {showFilters && (
        <LodgingFiltersModal params={params} onApply={p => setParams(prev => ({ ...prev, ...p }))} onClose={() => setShowFilters(false)} />
      )}
    </div>
  );
}
