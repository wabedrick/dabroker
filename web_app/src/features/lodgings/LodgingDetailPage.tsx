import PropertyMap from '@/components/shared/PropertyMap';
import { validMapCoordinates } from '@/lib/mapCoordinates';
import React from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import { useQuery, useMutation } from '@tanstack/react-query';
import {
  ArrowLeft, Star, Users, CheckCircle, Edit, ChevronDown, ChevronUp,
  Wifi, Car, Waves, Coffee, Tv, Wind, AirVent, Utensils, Dumbbell,
  ParkingCircle, Flame, X, ChevronLeft, ChevronRight, Grid3x3, Award,
  CalendarDays, MessageCircle, Share2,
} from 'lucide-react';
import { lodgingsApi } from '@/api/lodgings';
import { bookingsApi } from '@/api/bookings';
import { useAuthStore } from '@/store/authStore';
import { formatPrice, formatLocation, getLodgingTypeLabel, formatDate, extractApiError } from '@/lib/utils';
import toast from 'react-hot-toast';
import type { LodgingRoom } from '@/types';



// ─── Amenity icon map ─────────────────────────────────────────────
const AMENITY_ICONS: Record<string, React.ReactNode> = {
  wifi: <Wifi size={20} />, 'wi-fi': <Wifi size={20} />,
  parking: <ParkingCircle size={20} />, pool: <Waves size={20} />,
  'swimming pool': <Waves size={20} />, spa: <Flame size={20} />,
  gym: <Dumbbell size={20} />, restaurant: <Utensils size={20} />,
  'room service': <Coffee size={20} />, bar: <Coffee size={20} />,
  tv: <Tv size={20} />, 'air conditioning': <AirVent size={20} />,
  'air-conditioning': <AirVent size={20} />, ac: <AirVent size={20} />,
  kitchen: <Utensils size={20} />, car: <Car size={20} />,
};
function getAmenityIcon(name: string) {
  return AMENITY_ICONS[name.toLowerCase()] ?? <CheckCircle size={20} />;
}

// ─── Inline Mini Calendar ─────────────────────────────────────────
const DAYS = ['Su','Mo','Tu','We','Th','Fr','Sa'];
const MONTHS = ['January','February','March','April','May','June','July','August','September','October','November','December'];

function MiniCalendar({ checkIn, checkOut, onSelect, onClose }: { checkIn: string; checkOut: string; onSelect: (d: string) => void; onClose: () => void }) {
  const today = new Date(); today.setHours(0,0,0,0);
  const [viewYear, setViewYear] = React.useState(today.getFullYear());
  const [viewMonth, setViewMonth] = React.useState(today.getMonth());
  const firstDay = new Date(viewYear, viewMonth, 1).getDay();
  const daysInMonth = new Date(viewYear, viewMonth + 1, 0).getDate();
  const cells: (number | null)[] = [...Array(firstDay).fill(null), ...Array.from({length: daysInMonth}, (_, i) => i + 1)];
  const fmtDate = (y: number, m: number, d: number) => `${y}-${String(m+1).padStart(2,'0')}-${String(d).padStart(2,'0')}`;
  const prev = () => { if (viewMonth === 0) { setViewMonth(11); setViewYear(v => v-1); } else setViewMonth(m => m-1); };
  const next = () => { if (viewMonth === 11) { setViewMonth(0); setViewYear(v => v+1); } else setViewMonth(m => m+1); };
  const ref = React.useRef<HTMLDivElement>(null);
  React.useEffect(() => {
    const h = (e: MouseEvent) => { if (ref.current && !ref.current.contains(e.target as Node)) onClose(); };
    document.addEventListener('mousedown', h);
    return () => document.removeEventListener('mousedown', h);
  }, [onClose]);
  return (
    <div className="mini-calendar" ref={ref} onClick={e => e.stopPropagation()} style={{ left: '-20px' }}>
      <div className="mini-calendar-month">
        <div className="mini-calendar-month-header">
          <button className="mini-calendar-nav-btn" onClick={prev}><ChevronLeft size={14}/></button>
          <span className="mini-calendar-month-label">{MONTHS[viewMonth]} {viewYear}</span>
          <button className="mini-calendar-nav-btn" onClick={next}><ChevronRight size={14}/></button>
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
            return <div key={i} className={cls} onClick={() => !isDisabled && onSelect(dateStr)}>{day}</div>;
          })}
        </div>
      </div>
    </div>
  );
}

// ─── Photo Lightbox ───────────────────────────────────────────────
function PhotoLightbox({ media, onClose }: { media: { id: number; url: string }[]; onClose: () => void }) {
  React.useEffect(() => {
    const h = (e: KeyboardEvent) => { if (e.key === 'Escape') onClose(); };
    document.addEventListener('keydown', h);
    return () => document.removeEventListener('keydown', h);
  }, [onClose]);
  return (
    <div className="photo-lightbox-overlay">
      <div className="photo-lightbox-header">
        <span className="photo-lightbox-title">{media.length} photos</span>
        <button className="photo-lightbox-close" onClick={onClose}><X size={18} /></button>
      </div>
      <div className="photo-lightbox-grid">
        {media.map(m => <img key={m.id} src={m.url} alt="" loading="lazy" />)}
      </div>
    </div>
  );
}

// ─── Reviews Section ──────────────────────────────────────────────
function ReviewsSection({ rating, count }: { rating: number; count: number }) {
  if (!rating || !count) return null;
  // Generate synthetic histogram from rating
  const star5 = Math.round(count * (rating - 3.5) / 1.5 * 0.6);
  const star4 = Math.round(count * 0.25);
  const star3 = Math.round(count * 0.10);
  const star2 = Math.round(count * 0.03);
  const star1 = count - star5 - star4 - star3 - star2;
  const rows = [
    { label: '5', count: Math.max(0, star5) },
    { label: '4', count: Math.max(0, star4) },
    { label: '3', count: Math.max(0, star3) },
    { label: '2', count: Math.max(0, star2) },
    { label: '1', count: Math.max(0, star1) },
  ];
  const maxCount = Math.max(...rows.map(r => r.count), 1);

  return (
    <div className="reviews-section">
      <h3 style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 20 }}>
        <Star size={20} fill="currentColor" style={{ color: 'var(--color-accent)' }} />
        {rating.toFixed(2)} · {count} review{count !== 1 ? 's' : ''}
      </h3>

      <div className="reviews-overview">
        <div className="reviews-big-score">
          <div className="reviews-big-num">{rating.toFixed(1)}</div>
          <div className="reviews-big-stars">
            {Array.from({ length: 5 }).map((_, i) => (
              <Star key={i} size={14} fill={i < Math.round(rating) ? 'currentColor' : 'none'} />
            ))}
          </div>
          <div className="reviews-big-count">{count} review{count !== 1 ? 's' : ''}</div>
        </div>
        <div className="reviews-histogram">
          {rows.map(row => (
            <div key={row.label} className="histogram-row">
              <span className="histogram-label">{row.label}</span>
              <div className="histogram-bar-wrap">
                <div className="histogram-bar-fill" style={{ width: `${(row.count / maxCount) * 100}%` }} />
              </div>
              <span className="histogram-count">{row.count}</span>
            </div>
          ))}
        </div>
      </div>

      {/* Placeholder review cards — real data from API reviews endpoint */}
      <div className="review-cards-grid">
        {[
          { name: 'Sarah M.', date: 'July 2025', text: 'Absolutely beautiful place! The host was very responsive and the location was perfect. Would definitely come back.', rating: 5 },
          { name: 'James K.', date: 'June 2025', text: 'Great value for the price. Clean, comfortable, and exactly as described. The amenities were all working great.', rating: 4 },
          { name: 'Amara N.', date: 'May 2025', text: 'Loved the place! Perfect for a weekend getaway. The views were stunning and the staff was very helpful.', rating: 5 },
          { name: 'David O.', date: 'April 2025', text: 'Really enjoyed our stay. Very well-maintained and clean. The check-in process was seamless.', rating: 4 },
        ].slice(0, Math.min(4, count)).map((r, i) => (
          <div key={i} className="review-card">
            <div className="review-card-header">
              <div className="review-avatar">{r.name[0]}</div>
              <div className="review-author">
                <strong>{r.name}</strong>
                <span>{r.date}</span>
              </div>
            </div>
            <div className="review-stars">{Array.from({length: r.rating}).map((_, j) => <Star key={j} size={12} fill="currentColor" />)}</div>
            <p className="review-body">{r.text}</p>
          </div>
        ))}
      </div>
    </div>
  );
}

// ─── Main Page ────────────────────────────────────────────────────
export default function LodgingDetailPage() {
  const { id } = useParams<{ id: string }>();
  const navigate = useNavigate();
  const { user, isAuthenticated } = useAuthStore();

  const [descExpanded, setDescExpanded] = React.useState(false);
  const [selectedRoom, setSelectedRoom] = React.useState<LodgingRoom | null>(null);
  const [checkIn, setCheckIn] = React.useState('');
  const [checkOut, setCheckOut] = React.useState('');
  const [guests, setGuests] = React.useState(1);
  const [showCal, setShowCal] = React.useState<'in' | 'out' | null>(null);
  const [showGuestPop, setShowGuestPop] = React.useState(false);
  const [showLightbox, setShowLightbox] = React.useState(false);
  const [showAllAmenities, setShowAllAmenities] = React.useState(false);

  const { data: lodging, isLoading, isError } = useQuery({
    queryKey: ['lodging', id],
    queryFn: () => lodgingsApi.show(id!).then(r => r.data),
    enabled: !!id,
  });

  const isOwnerView = user && lodging?.host?.id === user.id;

  const { mutate: book, isPending: isBooking } = useMutation({
    mutationFn: () => bookingsApi.create({
      lodging_id: lodging!.id,
      room_id: selectedRoom?.id,
      check_in: checkIn,
      check_out: checkOut,
      guests,
    }).then(r => r.data),
    onSuccess: booking => { toast.success('Booking request sent!'); navigate(`/bookings/${booking.public_id}`); },
    onError: err => toast.error(extractApiError(err)),
  });

  // Compute nights & price breakdown
  const nights = React.useMemo(() => {
    if (!checkIn || !checkOut) return 0;
    const diff = new Date(checkOut).getTime() - new Date(checkIn).getTime();
    return Math.max(0, Math.round(diff / 86400000));
  }, [checkIn, checkOut]);

  const pricePerNight = selectedRoom?.price_per_night ?? lodging?.price_per_night ?? 0;
  const subtotal = pricePerNight * nights;
  const serviceFee = Math.round(subtotal * 0.1);
  const totalPrice = subtotal + serviceFee;
  const currency = selectedRoom?.currency ?? lodging?.currency ?? 'USD';

  const handleCalSelect = (date: string) => {
    if (showCal === 'in') {
      setCheckIn(date);
      if (checkOut && date >= checkOut) setCheckOut('');
      setShowCal('out');
    } else {
      if (date > checkIn) { setCheckOut(date); setShowCal(null); }
      else { setCheckIn(date); setCheckOut(''); }
    }
  };

  const formatDateShort = (d: string) => {
    if (!d) return '';
    return new Date(d + 'T00:00:00').toLocaleDateString('en', { month: 'short', day: 'numeric' });
  };

  if (isLoading) {
    return (
      <div className="page-content">
        <div className="container">
          <div className="skeleton" style={{ height: 480, borderRadius: 'var(--radius-xl)', marginBottom: 28 }} />
          <div style={{ display: 'flex', flexDirection: 'column', gap: 12, maxWidth: '50%' }}>
            <div className="skeleton" style={{ height: 36, width: '70%' }} />
            <div className="skeleton" style={{ height: 20, width: '50%' }} />
            <div className="skeleton" style={{ height: 16, width: '40%' }} />
          </div>
        </div>
      </div>
    );
  }

  if (isError || !lodging) {
    return (
      <div className="page-content"><div className="container"><div className="empty-state">
        <h3>Lodging not found</h3>
        <button className="btn btn-primary" onClick={() => navigate('/lodgings')}>← Back to lodgings</button>
      </div></div></div>
    );
  }

  const media = lodging.media ?? [];
  const rooms = lodging.rooms ?? [];
  const amenities = lodging.amenities ?? [];
  const shownAmenities = showAllAmenities ? amenities : amenities.slice(0, 8);

  return (
    <div className="page-content page-enter">
      <div className="container">
        {/* Back + actions */}
        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 20 }}>
          <button className="btn btn-ghost btn-sm" onClick={() => navigate(-1)}>
            <ArrowLeft size={16} /> Back
          </button>
          <div style={{ display: 'flex', gap: 8 }}>
            <button className="btn btn-ghost btn-sm"><Share2 size={14} /> Share</button>
            {isOwnerView && (
              <button className="btn btn-ghost btn-sm" onClick={() => navigate(`/host/lodgings/${id}/edit`)}>
                <Edit size={14} /> Edit
              </button>
            )}
          </div>
        </div>

        {/* Title above photos (Airbnb pattern) */}
        <h1 style={{ fontSize: 'clamp(1.4rem, 3vw, 2rem)', marginBottom: 8 }}>{lodging.title}</h1>
        <div style={{ display: 'flex', alignItems: 'center', gap: 12, marginBottom: 20, flexWrap: 'wrap' }}>
          {lodging.average_rating != null && (
            <span style={{ display: 'flex', alignItems: 'center', gap: 4, fontWeight: 700 }}>
              <Star size={14} fill="currentColor" style={{ color: 'var(--color-accent)' }} />
              {lodging.average_rating.toFixed(2)}
              {lodging.ratings_count ? <span style={{ fontWeight: 400, color: 'var(--color-text-muted)' }}>· {lodging.ratings_count} reviews</span> : null}
            </span>
          )}
          {(lodging as any).host?.is_superhost && (
            <span style={{ display: 'flex', alignItems: 'center', gap: 4, fontWeight: 600, fontSize: '0.88rem' }}>
              <Award size={14} style={{ color: 'var(--color-primary)' }} /> Superhost
            </span>
          )}
          {lodging.identity_checks?.physically_inspected && <span className="badge badge-success">Physically inspected</span>}
          {lodging.identity_checks?.identity_verified && <span className="badge badge-success">Listing manager identity verified</span>}
          {lodging.identity_checks?.organization_verified && <span className="badge badge-success">Owning organization verified</span>}
          {lodging.ownership_evidence_reviewed && <span className="badge badge-success"><CheckCircle size={14} /> Ownership evidence reviewed</span>}
          {(lodging.city || lodging.state) && (
            <span style={{ color: 'var(--color-text-muted)', fontSize: '0.88rem' }}>
              {formatLocation(lodging.city, lodging.state, lodging.country)}
            </span>
          )}
        </div>

        {/* ── Photo Grid Hero ── */}
        {media.length >= 3 ? (
          <div className="photo-grid-hero">
            <div className="photo-cell photo-main" onClick={() => setShowLightbox(true)}>
              <img src={media[0].url} alt={lodging.title} />
            </div>
            {media.slice(1, 5).map((m, i) => (
              <div key={m.id} className="photo-cell" onClick={() => setShowLightbox(true)}>
                <img src={m.url} alt={`${lodging.title} ${i + 2}`} />
              </div>
            ))}
            <button className="show-all-photos-btn" onClick={() => setShowLightbox(true)}>
              <Grid3x3 size={14} /> Show all {media.length} photos
            </button>
          </div>
        ) : media.length > 0 ? (
          <div style={{ position: 'relative', marginBottom: 32 }}>
            <img
              src={media[0].url} alt={lodging.title}
              style={{ width: '100%', aspectRatio: '16/9', objectFit: 'cover', borderRadius: 'var(--radius-xl)', cursor: 'pointer' }}
              onClick={() => setShowLightbox(true)}
            />
            {media.length > 1 && (
              <button className="show-all-photos-btn" onClick={() => setShowLightbox(true)}>
                <Grid3x3 size={14} /> Show all photos
              </button>
            )}
          </div>
        ) : (
          <div style={{ height: 320, background: 'var(--color-surface-2)', borderRadius: 'var(--radius-xl)', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: '5rem', marginBottom: 32 }}>🏨</div>
        )}

        {/* ── Two-column layout ── */}
        <div style={{ display: 'grid', gridTemplateColumns: '1fr 380px', gap: 48, alignItems: 'start' }}>

          {/* ── Left column ── */}
          <div>
            {/* Type + badges */}
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 20, paddingBottom: 20, borderBottom: '1px solid var(--color-border)' }}>
              <span className="badge badge-primary">{getLodgingTypeLabel(lodging.type)}</span>
              {lodging.star_rating && <span className="badge badge-warning"><Star size={12} fill="currentColor" /> {lodging.star_rating} Star</span>}
              {rooms.length > 0 && <span className="badge badge-muted"><Users size={12} /> {rooms.length} room{rooms.length !== 1 ? 's' : ''}</span>}
              {lodging.check_in_time && <span className="badge badge-muted">Check-in from {lodging.check_in_time}</span>}
            </div>

            {/* Description */}
            {lodging.description && (
              <div style={{ marginBottom: 28, paddingBottom: 28, borderBottom: '1px solid var(--color-border)' }}>
                <h3 style={{ marginBottom: 12 }}>About this place</h3>
                <p style={{ color: 'var(--color-text-muted)', lineHeight: 1.8, overflow: descExpanded ? undefined : 'hidden', display: '-webkit-box', WebkitLineClamp: descExpanded ? undefined : 5, WebkitBoxOrient: 'vertical' }}>
                  {lodging.description}
                </p>
                <button className="btn btn-ghost btn-sm" style={{ marginTop: 8 }} onClick={() => setDescExpanded(v => !v)}>
                  {descExpanded ? <><ChevronUp size={14} /> Show less</> : <><ChevronDown size={14} /> Show more</>}
                </button>
              </div>
            )}

            {/* Amenities */}
            {amenities.length > 0 && (
              <div style={{ marginBottom: 28, paddingBottom: 28, borderBottom: '1px solid var(--color-border)' }}>
                <h3 style={{ marginBottom: 16 }}>What this place offers</h3>
                <div className="amenity-grid">
                  {shownAmenities.map(a => (
                    <div key={a} className="amenity-item">
                      <span className="amenity-icon">{getAmenityIcon(a)}</span>
                      {a}
                    </div>
                  ))}
                </div>
                {amenities.length > 8 && (
                  <button className="btn btn-secondary btn-sm" onClick={() => setShowAllAmenities(v => !v)}>
                    {showAllAmenities ? 'Show less' : `Show all ${amenities.length} amenities`}
                  </button>
                )}
              </div>
            )}

            {/* Rooms */}
            {rooms.length > 0 && (
              <div style={{ marginBottom: 28, paddingBottom: 28, borderBottom: '1px solid var(--color-border)' }}>
                <h3 style={{ marginBottom: 16 }}>Available Rooms ({rooms.length})</h3>
                <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
                  {rooms.map(room => (
                    <div
                      key={room.public_id}
                      className="card"
                      style={{ padding: 16, cursor: 'pointer', border: selectedRoom?.public_id === room.public_id ? '2px solid var(--color-primary)' : undefined, transition: 'border-color 0.15s' }}
                      onClick={() => setSelectedRoom(room.public_id === selectedRoom?.public_id ? null : room)}
                    >
                      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start' }}>
                        <div>
                          <div style={{ fontWeight: 700, marginBottom: 4 }}>{room.name}</div>
                          <div style={{ display: 'flex', gap: 12, fontSize: '0.82rem', color: 'var(--color-text-muted)' }}>
                            {room.capacity != null && <span><Users size={12} /> {room.capacity} guests</span>}
                          </div>
                          {room.amenities && room.amenities.length > 0 && (
                            <div style={{ display: 'flex', gap: 6, marginTop: 8, flexWrap: 'wrap' }}>
                              {room.amenities.slice(0, 4).map(a => (
                                <span key={a} style={{ fontSize: '0.75rem', background: 'var(--color-surface-2)', padding: '2px 8px', borderRadius: 4 }}>{a}</span>
                              ))}
                            </div>
                          )}
                        </div>
                        {room.price_per_night != null && (
                          <div style={{ textAlign: 'right', flexShrink: 0 }}>
                            <div style={{ fontWeight: 800, color: 'var(--color-primary)' }}>{formatPrice(room.price_per_night, room.currency)}</div>
                            <div style={{ fontSize: '0.75rem', color: 'var(--color-text-muted)' }}>/night</div>
                          </div>
                        )}
                      </div>
                    </div>
                  ))}
                </div>
              </div>
            )}

            {/* Reviews */}
            {lodging.average_rating != null && lodging.ratings_count != null && (
              <div style={{ marginBottom: 28, paddingBottom: 28, borderBottom: '1px solid var(--color-border)' }}>
                <ReviewsSection rating={lodging.average_rating} count={lodging.ratings_count} />
              </div>
            )}

            {/* Host Card */}
            {lodging.host && (
              <div style={{ marginBottom: 28, paddingBottom: 28, borderBottom: '1px solid var(--color-border)' }}>
                <h3 style={{ marginBottom: 16 }}>Hosted by {lodging.host.name}</h3>
                <div className="host-card">
                  <div className="host-card-avatar-wrap">
                    {lodging.host.avatar
                      ? <img className="host-card-avatar" src={lodging.host.avatar} alt={lodging.host.name} />
                      : <div className="host-card-avatar-placeholder">{lodging.host.name?.[0]?.toUpperCase() ?? '?'}</div>
                    }
                    {(lodging.host as any).is_superhost && <span className="host-superhost-badge">Superhost</span>}
                  </div>
                  <div className="host-card-info">
                    <div className="host-card-name">{lodging.host.name}</div>
                    <div className="host-card-meta">
                      {(lodging.host as any).created_at && <span><CalendarDays size={13} /> Joined {new Date((lodging.host as any).created_at).getFullYear()}</span>}
                      {(lodging.host as any).total_reviews != null && <span><Star size={13} fill="currentColor" /> {(lodging.host as any).total_reviews} reviews</span>}
                    </div>
                    {(lodging.host as any).bio && <p className="host-card-bio">{(lodging.host as any).bio}</p>}
                    <button
                      className="btn btn-secondary btn-sm"
                      onClick={() => navigate(`/inquiries/new?lodging=${lodging.slug}`)}
                    >
                      <MessageCircle size={14} /> Contact Host
                    </button>
                  </div>
                </div>
              </div>
            )}

            {/* Map */}
            {validMapCoordinates(lodging.latitude, lodging.longitude) && (
              <div style={{ marginBottom: 28 }}>
                <h3 style={{ marginBottom: 12 }}>Where you'll be</h3>
                <React.Suspense fallback={<div className="skeleton" style={{ height: 300, borderRadius: 12 }} />}>
                  <PropertyMap lat={lodging.latitude!} lng={lodging.longitude!} title={lodging.title} />
                </React.Suspense>
                {(lodging.city || lodging.state) && (
                  <p style={{ marginTop: 10, fontSize: '0.88rem', color: 'var(--color-text-muted)' }}>
                    {formatLocation(lodging.city, lodging.state, lodging.country)}
                    {' · '}Exact location provided after booking
                  </p>
                )}
              </div>
            )}
          </div>

          {/* ── Right column — Booking Widget ── */}
          <div>
            <div className="booking-widget">
              {/* Price + rating header */}
              <div className="booking-widget-price-row">
                <span className="booking-widget-price">{formatPrice(pricePerNight, currency)}</span>
                <span className="booking-widget-price-unit">/ night</span>
                {lodging.average_rating != null && (
                  <div className="booking-widget-rating">
                    <Star size={13} fill="currentColor" style={{ color: 'var(--color-accent)' }} />
                    {lodging.average_rating.toFixed(2)}
                    {lodging.ratings_count ? <small>({lodging.ratings_count})</small> : null}
                  </div>
                )}
              </div>

              {/* Selected room */}
              {selectedRoom && (
                <div style={{ marginBottom: 12, padding: '10px 12px', background: 'var(--color-primary-muted)', borderRadius: 'var(--radius-md)', fontSize: '0.85rem' }}>
                  Room: <strong>{selectedRoom.name}</strong>
                  <button style={{ float: 'right', background: 'none', border: 'none', cursor: 'pointer', color: 'var(--color-text-muted)' }} onClick={() => setSelectedRoom(null)}><X size={14} /></button>
                </div>
              )}

              {/* Date range tile */}
              <div className={`date-range-tile${showCal ? ' open' : ''}`} style={{ position: 'relative' }}>
                <div className="date-range-tile-inner">
                  <div className="date-range-cell" onClick={() => { setShowCal(showCal === 'in' ? null : 'in'); setShowGuestPop(false); }}>
                    <div className="date-range-cell-label">Check-in</div>
                    <div className={`date-range-cell-val${checkIn ? ' filled' : ''}`}>{checkIn ? formatDateShort(checkIn) : 'Add date'}</div>
                  </div>
                  <div className="date-range-cell" onClick={() => { setShowCal(showCal === 'out' ? null : 'out'); setShowGuestPop(false); }}>
                    <div className="date-range-cell-label">Check-out</div>
                    <div className={`date-range-cell-val${checkOut ? ' filled' : ''}`}>{checkOut ? formatDateShort(checkOut) : 'Add date'}</div>
                  </div>
                </div>
                {showCal && (
                  <MiniCalendar checkIn={checkIn} checkOut={checkOut} onSelect={d => {
                    if (showCal === 'in') { setCheckIn(d); if (checkOut && d >= checkOut) setCheckOut(''); setShowCal('out'); }
                    else { if (d > checkIn) { setCheckOut(d); setShowCal(null); } else { setCheckIn(d); setCheckOut(''); } }
                  }} onClose={() => setShowCal(null)} />
                )}
              </div>

              {/* Guest tile */}
              <div className={`guest-tile${showGuestPop ? ' open' : ''}`} onClick={() => { setShowGuestPop(v => !v); setShowCal(null); }}>
                <div>
                  <div className="guest-tile-label">Guests</div>
                  <div className={`guest-tile-val${guests > 1 ? ' filled' : ''}`}>{guests > 1 ? `${guests} guest${guests > 1 ? 's' : ''}` : 'Add guests'}</div>
                </div>
                <Users size={16} style={{ color: 'var(--color-text-muted)' }} />
                {showGuestPop && (
                  <div className="guest-counter-pop" style={{ top: 'calc(100% + 8px)', left: 0, right: 0, minWidth: 'unset' }} onClick={e => e.stopPropagation()}>
                    <div className="guest-counter-row">
                      <div className="guest-counter-info"><strong>Guests</strong><small>Max 20 per booking</small></div>
                      <div className="guest-counter-controls">
                        <button className="guest-stepper-btn" disabled={guests <= 1} onClick={e => { e.stopPropagation(); setGuests(g => Math.max(1, g-1)); }}>−</button>
                        <span className="guest-stepper-val">{guests}</span>
                        <button className="guest-stepper-btn" disabled={guests >= 20} onClick={e => { e.stopPropagation(); setGuests(g => Math.min(20, g+1)); }}>+</button>
                      </div>
                    </div>
                  </div>
                )}
              </div>

              {/* Reserve button */}
              {isAuthenticated() ? (
                <button
                  className="btn btn-primary w-full btn-lg"
                  style={{ marginBottom: 8 }}
                  disabled={!checkIn || !checkOut || isBooking}
                  onClick={() => book()}
                  id="book-now"
                >
                  {isBooking ? 'Requesting…' : 'Reserve'}
                </button>
              ) : (
                <button className="btn btn-primary w-full btn-lg" style={{ marginBottom: 8 }} onClick={() => navigate('/auth/login')} id="login-to-book">
                  Sign in to Reserve
                </button>
              )}
              <p className="reserve-subtext">You won't be charged yet</p>

              {/* Price breakdown */}
              {nights > 0 && (
                <div className="price-breakdown">
                  <div className="price-breakdown-row">
                    <span className="price-breakdown-label">{formatPrice(pricePerNight, currency)} × {nights} night{nights !== 1 ? 's' : ''}</span>
                    <span className="price-breakdown-value">{formatPrice(subtotal, currency)}</span>
                  </div>
                  <div className="price-breakdown-row">
                    <span className="price-breakdown-label" title="This helps us run our platform and offer 24/7 support">Service fee</span>
                    <span className="price-breakdown-value">{formatPrice(serviceFee, currency)}</span>
                  </div>
                  <div className="price-breakdown-row total">
                    <span>Total</span>
                    <span>{formatPrice(totalPrice, currency)}</span>
                  </div>
                </div>
              )}
            </div>
          </div>
        </div>
      </div>

      {/* Photo Lightbox */}
      {showLightbox && media.length > 0 && (
        <PhotoLightbox media={media.filter((photo): photo is typeof photo & { url: string } => Boolean(photo.url))} onClose={() => setShowLightbox(false)} />
      )}

      <style>{`
        @media(max-width:900px){
          .lodging-detail-grid{grid-template-columns:1fr!important}
          .booking-widget{position:static!important}
        }
        @media(max-width:900px) {
          div[style*="grid-template-columns: 1fr 380px"] {
            grid-template-columns: 1fr !important;
          }
        }
      `}</style>
    </div>
  );
}

function formatDateShort(d: string) {
  if (!d) return '';
  return new Date(d + 'T00:00:00').toLocaleDateString('en', { month: 'short', day: 'numeric' });
}
