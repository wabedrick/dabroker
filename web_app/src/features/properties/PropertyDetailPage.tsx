import PropertyMap from '@/components/shared/PropertyMap';
import { validMapCoordinates } from '@/lib/mapCoordinates';
import React, { useState, useEffect } from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import {
  MapPin, Heart, MessageSquare, Share2, Edit, Trash2, ArrowLeft,
  CheckCircle, PlayCircle, Box, AlertCircle, ArrowUp, ArrowDown,
  Bed, Bath, Ruler
} from 'lucide-react';
import { Swiper, SwiperSlide } from 'swiper/react';
import { Navigation, Pagination } from 'swiper/modules';
import 'swiper/css';
import 'swiper/css/navigation';
import 'swiper/css/pagination';
import { propertiesApi } from '@/api/properties';
import BlockButton from '@/components/safety/BlockButton';
import ReportButton from '@/components/safety/ReportButton';
import { useAuthStore } from '@/store/authStore';
import { formatArea, formatPrice, formatTimeAgo, extractApiError, capitalize } from '@/lib/utils';
import type { Property } from '@/types';
import toast from 'react-hot-toast';
import { listerRole } from './listerRole';
import { viewingRequestMessage } from './viewingRequest';



const normalizeMetadataKey = (raw: string) => raw.trim().toLowerCase().replace(/-/g, '_').replace(/\s+/g, '_');

const formatMetadataKey = (raw: string) => capitalize(raw.replace(/_/g, ' ').replace(/-/g, ' ').trim());

const titleCase = (str: string) => str.toLowerCase().split(' ').map(w => w.charAt(0).toUpperCase() + w.slice(1)).join(' ');

const isUsefulMetadataValue = (value: any) => {
  if (value == null) return false;
  if (typeof value === 'string') {
    const trimmed = value.trim();
    return trimmed.length > 0 && trimmed.toLowerCase() !== 'null';
  }
  if (Array.isArray(value)) return value.length > 0;
  if (typeof value === 'object') return Object.keys(value).length > 0;
  return true;
};

const formatMetadataValue = (value: any): string => {
  if (value == null) return '-';
  if (typeof value === 'boolean') return value ? 'Yes' : 'No';
  if (typeof value === 'number') return new Intl.NumberFormat('en-US').format(value);
  if (typeof value === 'string') {
    const trimmed = value.trim();
    if (!trimmed) return '-';
    if (!isNaN(Date.parse(trimmed)) && trimmed.includes('-')) {
      return new Date(trimmed).toLocaleDateString('en-US', { year: 'numeric', month: 'short', day: 'numeric' });
    }
    return trimmed;
  }
  return String(value);
};

export default function PropertyDetailPage() {
  const { id } = useParams<{ id: string }>();
  const navigate = useNavigate();
  const { user, isAuthenticated } = useAuthStore();
  const qc = useQueryClient();

  const [isFav, setIsFav] = useState(false);
  const [descExpanded, setDescExpanded] = useState(false);
  const [showInquiry, setShowInquiry] = useState(false);
  const [inquiryMsg, setInquiryMsg] = useState('');
  const [requestViewing, setRequestViewing] = useState(false);
  const [visitTime, setVisitTime] = useState('');
  const [currentSlide, setCurrentSlide] = useState(1);

  const { data: propertyResponse, isLoading, isError } = useQuery<any>({
    queryKey: ['property', id],
    queryFn: () => propertiesApi.show(id!).then((r) => r.data),
    enabled: !!id,
  });

  const property: Property | undefined = propertyResponse?.data ? propertyResponse.data : propertyResponse;

  useEffect(() => {
    if (property) {
      setIsFav(property.is_favorited ?? false);
    }
  }, [property]);

  const isOwner = user && property?.owner?.id === user.id;

  const { mutate: toggleFav } = useMutation({
    mutationFn: () =>
      isFav
        ? propertiesApi.removeFavorite(property!.id).then((r) => r.data)
        : propertiesApi.addFavorite(property!.id).then((r) => r.data),
    onMutate: () => setIsFav((v) => !v),
    onError: (err) => { setIsFav((v) => !v); toast.error(extractApiError(err)); },
    onSuccess: () => qc.invalidateQueries({ queryKey: ['favorites'] }),
  });

  const { mutate: sendInquiry, isPending: isSending } = useMutation({
    mutationFn: async () => {
      const message = requestViewing ? viewingRequestMessage(visitTime, inquiryMsg) : inquiryMsg.trim();
      return (await propertiesApi.contact(property!.id, { message })).data;
    },
    onSuccess: () => {
      toast.success(requestViewing ? 'Viewing request sent to the owner.' : 'Message sent to the owner.');
      setShowInquiry(false);
      setInquiryMsg('');
      setRequestViewing(false);
      setVisitTime('');
    },
    onError: (err) => toast.error(extractApiError(err)),
  });

  const { mutate: deleteProperty } = useMutation({
    mutationFn: () => propertiesApi.delete(property!.id).then((r) => r.data),
    onSuccess: () => {
      toast.success('Property deleted.');
      navigate('/');
    },
    onError: (err) => toast.error(extractApiError(err)),
  });

  const { mutate: toggleAvailability } = useMutation({
    mutationFn: (isAvailable: boolean) => {
      const fd = new FormData();
      fd.append('is_available', isAvailable ? '1' : '0');
      return propertiesApi.update(property!.id, fd).then(r => r.data);
    },
    onSuccess: () => {
      toast.success('Availability updated');
      qc.invalidateQueries({ queryKey: ['property', id] });
    },
    onError: (err) => toast.error(extractApiError(err)),
  });

  if (isLoading) {
    return (
      <div className="page-content" style={{ maxWidth: 800, margin: '0 auto', background: 'var(--color-surface)' }}>
        <div className="skeleton" style={{ height: '400px', width: '100%', borderRadius: 0 }} />
        <div style={{ padding: 24, display: 'flex', flexDirection: 'column', gap: 16 }}>
          <div className="skeleton" style={{ height: 36, width: '40%' }} />
          <div className="skeleton" style={{ height: 24, width: '60%' }} />
          <div className="skeleton" style={{ height: 16, width: '30%' }} />
        </div>
      </div>
    );
  }

  if (isError || !property) {
    return (
      <div className="page-content" style={{ maxWidth: 800, margin: '0 auto' }}>
        <div className="empty-state">
          <AlertCircle size={48} style={{ color: 'var(--color-danger)', marginBottom: 16 }} />
          <h3>Property not found</h3>
          <p style={{ color: 'var(--color-text-muted)' }}>Unable to load property details.</p>
          <button className="btn btn-primary" onClick={() => navigate('/')} style={{ marginTop: 24 }}>← Back to listings</button>
        </div>
      </div>
    );
  }

  const media = property.gallery ?? [];
  const locationStr = [property.city, property.state].filter(Boolean).join(', ');

  const extractKeyFacts = () => {
    const meta = property.metadata || {};
    const facts: { label: string, value: string }[] = [];
    const consumedKeys = new Set<string>();

    const findValue = (matchers: string[]) => {
      for (const [k, v] of Object.entries(meta)) {
        const nk = normalizeMetadataKey(k);
        if (matchers.includes(nk)) {
          const val = formatMetadataValue(v);
          if (val !== '-' && val.trim() !== '') {
            consumedKeys.add(nk);
            return val;
          }
        }
      }
      return null;
    };

    const findValueByContains = (needles: string[]) => {
      for (const [k, v] of Object.entries(meta)) {
        const nk = normalizeMetadataKey(k);
        if (needles.some(n => nk.includes(n))) {
          const val = formatMetadataValue(v);
          if (val !== '-' && val.trim() !== '') {
            consumedKeys.add(nk);
            return val;
          }
        }
      }
      return null;
    };

    const addFact = (label: string, value: string | null) => {
      if (value) facts.push({ label, value });
    };

    addFact('Beds', findValue(['bedrooms', 'beds', 'bed_rooms', 'bedroom_count']));
    addFact('Baths', findValue(['bathrooms', 'baths', 'bath_rooms', 'bathroom_count']));
    addFact('Parking', findValue(['parking', 'parking_spaces', 'garage', 'garage_spaces']));
    addFact('Floor', findValue(['floor', 'floor_number', 'level']));
    addFact('Furnishing', findValue(['furnished', 'furnishing', 'furnish_status']) ?? findValueByContains(['furnish']));
    addFact('Pets', findValue(['pet_friendly', 'pets_allowed', 'pets']) ?? findValueByContains(['pet']));
    addFact('Fees', findValue(['hoa_fee', 'association_fee', 'maintenance_fee']) ?? findValueByContains(['hoa', 'fee', 'maintenance']));
    addFact('Lot', findValue(['lot_size', 'land_size', 'plot_size']) ?? findValueByContains(['lot', 'land', 'plot']));

    return { facts: facts.slice(0, 8), consumedKeys };
  };

  const { facts: keyFacts, consumedKeys } = extractKeyFacts();

  const remainingMetaEntries = Object.entries(property.metadata || {})
    .filter(([k, v]) => {
      const nk = normalizeMetadataKey(k);
      if (nk.startsWith('_') || nk.includes('internal') || nk === 'pivot' || nk === 'deleted_at') return false;
      if (consumedKeys.has(nk)) return false;
      return isUsefulMetadataValue(v);
    })
    .sort((a, b) => formatMetadataKey(a[0]).localeCompare(formatMetadataKey(b[0])));

  const priceHistory = (property.price_history || []).sort((a, b) => new Date(b.recorded_at).getTime() - new Date(a.recorded_at).getTime());

  return (
    <div className="page-content" style={{ padding: 0, paddingBottom: 100, background: 'var(--color-background)' }}>

      {/* Mobile-like AppBar */}
      <div style={{ position: 'sticky', top: 'var(--navbar-height)', zIndex: 10, background: 'var(--color-surface)', borderBottom: '1px solid var(--color-surface-2)', display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '12px 20px', maxWidth: 800, margin: '0 auto' }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 16 }}>
          <button className="icon-btn" onClick={() => navigate(-1)} aria-label="Back"><ArrowLeft size={20} /></button>
          <span style={{ fontWeight: 600, fontSize: '1.1rem', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', maxWidth: 220 }}>
            {property.title}
          </span>
        </div>
        <div style={{ display: 'flex', gap: 8 }}>
          <button className="icon-btn" onClick={() => navigator.share?.({ title: property.title, url: window.location.href })} title="Share"><Share2 size={20} /></button>
          {!isOwner && <ReportButton type="property" id={property.id} iconOnly />}
          {isOwner && (
            <>
              <button className="icon-btn" onClick={() => navigate(`/properties/${property.id}/edit`)} title="Edit"><Edit size={20} /></button>
              <button className="icon-btn" style={{ color: 'var(--color-danger)' }} onClick={() => { if (confirm('Delete this property?')) deleteProperty(); }} title="Delete"><Trash2 size={20} /></button>
            </>
          )}
        </div>
      </div>

      <div style={{ maxWidth: 800, margin: '0 auto', background: 'var(--color-surface)', minHeight: '100vh' }}>

        {/* Full Width Gallery */}
        <div style={{ position: 'relative', width: '100%', aspectRatio: '16/9', background: 'var(--color-surface-2)' }}>
          {media.length > 0 ? (
            <>
              <Swiper
                modules={[Navigation, Pagination]}
                onSlideChange={(swiper) => setCurrentSlide(swiper.activeIndex + 1)}
                style={{ width: '100%', height: '100%' }}
              >
                {media.map((m) => (
                  <SwiperSlide key={m.id}>
                    <img src={m.url} alt={property.title} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
                  </SwiperSlide>
                ))}
              </Swiper>
              <div style={{ position: 'absolute', top: 16, right: 16, zIndex: 2, background: 'rgba(0,0,0,0.6)', color: '#fff', padding: '4px 10px', borderRadius: 20, fontSize: '0.8rem', fontWeight: 600 }}>
                {currentSlide}/{media.length}
              </div>
              {!isOwner && media[currentSlide - 1] && (
                <div style={{ position: 'absolute', bottom: 16, right: 16, zIndex: 2, background: 'var(--color-surface)', borderRadius: 20 }}>
                  <ReportButton type="photo" id={media[currentSlide - 1].id} />
                </div>
              )}
            </>
          ) : (
            <div style={{ width: '100%', height: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: '4rem', color: 'var(--color-text-faint)' }}>🏠</div>
          )}
        </div>

        <div style={{ padding: 24 }}>
          {/* Owner specific toggle */}
          {isOwner && (
            <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: 16, background: 'var(--color-surface-2)', borderRadius: 12, marginBottom: 20 }}>
              <span style={{ fontWeight: 600 }}>Property Available?</span>
              <label className="switch">
                <input type="checkbox" checked={property.is_available !== false} onChange={(e) => toggleAvailability(e.target.checked)} />
                <span className="slider round"></span>
              </label>
            </div>
          )}

          {/* Price & Badges */}
          <div style={{ fontSize: '2rem', fontWeight: 800, color: 'var(--color-primary)', letterSpacing: '-0.03em', marginBottom: 12 }}>
            {formatPrice(property.price, property.currency)}
            {property.category === 'rent' && <span style={{ fontSize: '1rem', fontWeight: 400, color: 'var(--color-text-muted)' }}> / month</span>}
          </div>

          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, marginBottom: 16 }}>
            {property.identity_checks?.physically_inspected && <span className="badge badge-success">Physically inspected</span>}
            {property.identity_checks?.identity_verified && <span className="badge badge-success">Listing manager identity verified</span>}
            {property.identity_checks?.organization_verified && <span className="badge badge-success">Owning organization verified</span>}
            {property.verified_at && <span className="badge badge-success" style={{ display: 'flex', alignItems: 'center', gap: 4, padding: '4px 8px' }}><CheckCircle size={12} /> Ownership evidence reviewed</span>}
            {property.updated_at && <span className="badge badge-muted" style={{ padding: '4px 8px' }}>Updated {formatTimeAgo(property.updated_at)}</span>}
          </div>

          {locationStr && (
            <div style={{ display: 'flex', alignItems: 'flex-start', gap: 8, color: 'var(--color-text-muted)', marginBottom: 6 }}>
              <MapPin size={18} style={{ flexShrink: 0, marginTop: 2 }} />
              <span style={{ fontSize: '1.05rem' }}>{locationStr}</span>
            </div>
          )}
          {property.address && (
            <div style={{ color: 'var(--color-text-faint)', fontSize: '0.95rem', marginLeft: 26, marginBottom: 24 }}>
              {property.address}
            </div>
          )}

          {/* Decision Snapshot */}
          <div style={{ background: 'var(--color-surface-2)', padding: 16, borderRadius: 16, marginBottom: 24 }}>
            <div style={{ color: 'var(--color-text-muted)', fontSize: '0.85rem', marginBottom: 12, fontWeight: 500 }}>Decision snapshot</div>
            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 16 }}>
              <div>
                <div style={{ color: 'var(--color-text-muted)', fontSize: '0.8rem', marginBottom: 4 }}>Unit price</div>
                <div style={{ fontWeight: 600, fontSize: '0.95rem', color: 'var(--color-text)' }}>
                  {property.price && property.size && property.size > 0 ? `${property.currency || 'USD'} ${new Intl.NumberFormat('en-US').format(Math.round(property.price / property.size))}/${property.size_unit || 'unit'}` : '-'}
                </div>
              </div>
              <div>
                <div style={{ color: 'var(--color-text-muted)', fontSize: '0.8rem', marginBottom: 4 }}>Last price move</div>
                <div style={{ fontWeight: 600, fontSize: '0.95rem', color: 'var(--color-text)' }}>
                  {priceHistory.length > 1 ? (
                    (() => {
                      const diff = priceHistory[0].price - priceHistory[1].price;
                      return `${diff > 0 ? '+' : ''}${formatPrice(diff, property.currency)}`;
                    })()
                  ) : '-'}
                </div>
              </div>
              <div>
                <div style={{ color: 'var(--color-text-muted)', fontSize: '0.8rem', marginBottom: 4 }}>Listed</div>
                <div style={{ fontWeight: 600, fontSize: '0.95rem', color: 'var(--color-text)' }}>
                  {property.created_at ? new Date(property.created_at).toLocaleDateString('en-US', { year: 'numeric', month: 'short', day: 'numeric' }) : '-'}
                </div>
              </div>
              <div>
                <div style={{ color: 'var(--color-text-muted)', fontSize: '0.8rem', marginBottom: 4 }}>Price</div>
                <div style={{ fontWeight: 600, fontSize: '0.95rem', color: 'var(--color-text)' }}>
                  {property.price ? formatPrice(property.price, property.currency) : '-'}
                </div>
              </div>
            </div>
          </div>

          {/* Key Facts */}
          {keyFacts.length > 0 && (
            <div style={{ marginBottom: 24 }}>
              <h3 style={{ fontSize: '1.25rem', marginBottom: 16, fontWeight: 700 }}>Key facts</h3>
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(110px, 1fr))', gap: 12 }}>
                {keyFacts.map(fact => (
                  <div key={fact.label} style={{ background: 'var(--color-surface-2)', padding: '12px 16px', borderRadius: 12 }}>
                    <div style={{ color: 'var(--color-text-muted)', fontSize: '0.75rem', marginBottom: 4, textTransform: 'uppercase', letterSpacing: '0.5px' }}>{fact.label}</div>
                    <div style={{ fontWeight: 600, fontSize: '0.95rem', color: 'var(--color-text)' }}>{fact.value}</div>
                  </div>
                ))}
              </div>
            </div>
          )}

          {/* Info Chips */}
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 12, marginBottom: 32 }}>
            {property.type && (
              <div style={{ background: 'var(--color-surface-2)', padding: '10px 14px', borderRadius: 10 }}>
                <div style={{ color: 'var(--color-text-muted)', fontSize: '0.75rem', marginBottom: 2 }}>Type</div>
                <div style={{ fontWeight: 600, fontSize: '0.9rem' }}>{titleCase(property.type.replace('_', ' '))}</div>
              </div>
            )}
            {property.category && (
              <div style={{ background: 'var(--color-surface-2)', padding: '10px 14px', borderRadius: 10 }}>
                <div style={{ color: 'var(--color-text-muted)', fontSize: '0.75rem', marginBottom: 2 }}>Listing Type</div>
                <div style={{ fontWeight: 600, fontSize: '0.9rem' }}>{property.category === 'rent' ? 'For Rent' : 'For Sale'}</div>
              </div>
            )}
            {property.size != null && property.size_unit != null && (
              <div style={{ background: 'var(--color-surface-2)', padding: '10px 14px', borderRadius: 10 }}>
                <div style={{ color: 'var(--color-text-muted)', fontSize: '0.75rem', marginBottom: 2 }}>Size</div>
                <div style={{ fontWeight: 600, fontSize: '0.9rem' }}>{formatArea(property.size)} {property.size_unit}</div>
              </div>
            )}
            {property.type?.toLowerCase() !== 'land' && property.house_age != null && (
              <div style={{ background: 'var(--color-surface-2)', padding: '10px 14px', borderRadius: 10 }}>
                <div style={{ color: 'var(--color-text-muted)', fontSize: '0.75rem', marginBottom: 2 }}>Built</div>
                <div style={{ fontWeight: 600, fontSize: '0.9rem' }}>{property.house_age} yrs</div>
              </div>
            )}
            {property.status != null && (
              <div style={{ background: 'var(--color-surface-2)', padding: '10px 14px', borderRadius: 10 }}>
                <div style={{ color: 'var(--color-text-muted)', fontSize: '0.75rem', marginBottom: 2 }}>Status</div>
                <div style={{ fontWeight: 600, fontSize: '0.9rem' }}>{titleCase(property.status)}</div>
              </div>
            )}
          </div>

          {/* Owner Card */}
          {property.owner && (
            <div style={{ padding: 16, border: '1px solid var(--color-surface-2)', borderRadius: 16, display: 'flex', alignItems: 'center', gap: 16, marginBottom: 32 }}>
              <div style={{ width: 56, height: 56, borderRadius: '50%', background: 'var(--color-primary-light)', display: 'flex', alignItems: 'center', justifyContent: 'center', color: 'var(--color-primary)', fontSize: '1.4rem', fontWeight: 700, overflow: 'hidden' }}>
                {property.owner.avatar ? <img src={property.owner.avatar} alt={property.owner.name} style={{ width: '100%', height: '100%', objectFit: 'cover' }} /> : (property.owner.name?.[0]?.toUpperCase() ?? '?')}
              </div>
              <div style={{ flex: 1 }}>
                <div style={{ fontWeight: 700, fontSize: '1.1rem', marginBottom: 4 }}>{property.owner.name}</div>
                {listerRole(property.category) && <div style={{ color: 'var(--color-text-muted)', fontSize: '0.9rem' }}>{listerRole(property.category)}</div>}
              </div>
              <button className="icon-btn" aria-label="Chat with owner" onClick={() => setShowInquiry(true)}>
                <MessageSquare size={20} />
              </button>
            </div>
          )}
          {property.owner && !isOwner && (
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, margin: '-20px 0 32px' }}>
              <ReportButton type="user" id={property.owner.id} label={`Report ${property.owner.name}`} />
              <BlockButton userId={property.owner.id} name={property.owner.name} />
            </div>
          )}

          {/* Overview */}
          {property.description && (
            <div style={{ marginBottom: 32 }}>
              <h3 style={{ fontSize: '1.25rem', marginBottom: 16, fontWeight: 700 }}>Overview</h3>
              <p style={{
                color: 'var(--color-text)',
                lineHeight: 1.6,
                fontSize: '1.05rem',
                overflow: descExpanded ? undefined : 'hidden',
                display: '-webkit-box',
                WebkitLineClamp: descExpanded ? undefined : 6,
                WebkitBoxOrient: 'vertical',
                whiteSpace: 'pre-line'
              }}>
                {property.description}
              </p>
              <button className="btn btn-ghost" style={{ padding: 0, marginTop: 8, color: 'var(--color-primary)', fontWeight: 600, height: 'auto', minHeight: 'auto' }} onClick={() => setDescExpanded(v => !v)}>
                {descExpanded ? 'Show less' : 'Read more'}
              </button>
            </div>
          )}

          {/* Amenities */}
          {property.amenities && property.amenities.length > 0 && (
            <div style={{ marginBottom: 32 }}>
              <h3 style={{ fontSize: '1.25rem', marginBottom: 16, fontWeight: 700 }}>Amenities</h3>
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 10 }}>
                {property.amenities.map(a => (
                  <span key={a} style={{ padding: '8px 14px', background: 'var(--color-surface-2)', borderRadius: 20, fontSize: '0.9rem', color: 'var(--color-text)' }}>
                    {titleCase(a)}
                  </span>
                ))}
              </div>
            </div>
          )}

          {/* Details */}
          {remainingMetaEntries.length > 0 && (
            <div style={{ marginBottom: 32 }}>
              <h3 style={{ fontSize: '1.25rem', marginBottom: 16, fontWeight: 700 }}>Details</h3>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
                {remainingMetaEntries.map(([k, v]) => (
                  <div key={k} style={{ display: 'flex', borderBottom: '1px solid var(--color-surface-2)', paddingBottom: 12 }}>
                    <div style={{ flex: 2, color: 'var(--color-text-muted)', fontSize: '0.95rem' }}>{formatMetadataKey(k)}</div>
                    <div style={{ flex: 3, fontWeight: 500, fontSize: '0.95rem', color: 'var(--color-text)' }}>{formatMetadataValue(v)}</div>
                  </div>
                ))}
              </div>
            </div>
          )}

          {/* Virtual Tour & Video */}
          {(property.video_url || property.virtual_tour_url) && (
            <div style={{ marginBottom: 32 }}>
              <h3 style={{ fontSize: '1.25rem', marginBottom: 16, fontWeight: 700 }}>Virtual Tour & Video</h3>
              <div style={{ display: 'flex', gap: 12 }}>
                {property.video_url && (
                  <a href={property.video_url} target="_blank" rel="noreferrer" style={{ flex: 1, textDecoration: 'none' }}>
                    <button className="btn" style={{ width: '100%', background: 'var(--color-danger)', color: '#fff', padding: '14px', borderRadius: 12 }}>
                      <PlayCircle size={18} style={{ marginRight: 8 }} /> Watch Video
                    </button>
                  </a>
                )}
                {property.virtual_tour_url && (
                  <a href={property.virtual_tour_url} target="_blank" rel="noreferrer" style={{ flex: 1, textDecoration: 'none' }}>
                    <button className="btn btn-primary" style={{ width: '100%', padding: '14px', borderRadius: 12 }}>
                      <Box size={18} style={{ marginRight: 8 }} /> 3D Tour
                    </button>
                  </a>
                )}
              </div>
            </div>
          )}

          {/* Map & Location */}
          {validMapCoordinates(property.latitude, property.longitude) && (
            <div style={{ marginBottom: 32 }}>
              <h3 style={{ fontSize: '1.25rem', marginBottom: 16, fontWeight: 700 }}>Location Map</h3>
              <div style={{ height: 300, borderRadius: 16, overflow: 'hidden' }}>
                <React.Suspense fallback={<div className="skeleton" style={{ height: '100%', width: '100%' }} />}>
                  <PropertyMap lat={property.latitude!} lng={property.longitude!} title={property.title} />
                </React.Suspense>
              </div>
            </div>
          )}

          {/* Nearby Places */}
          {property.nearby_places && property.nearby_places.length > 0 && (
            <div style={{ marginBottom: 32 }}>
              <h3 style={{ fontSize: '1.25rem', marginBottom: 16, fontWeight: 700 }}>Nearby Places</h3>
              <div style={{ display: 'flex', flexDirection: 'column' }}>
                {property.nearby_places.map((place, idx) => (
                  <div key={idx} style={{ display: 'flex', alignItems: 'center', padding: '12px 0', borderBottom: '1px solid var(--color-surface-2)' }}>
                    <MapPin size={20} style={{ color: 'var(--color-primary)', marginRight: 16 }} />
                    <div style={{ flex: 1 }}>
                      <div style={{ fontWeight: 600, fontSize: '0.95rem' }}>{place.name}</div>
                      <div style={{ color: 'var(--color-text-muted)', fontSize: '0.8rem' }}>{place.type.toUpperCase()}</div>
                    </div>
                    <div style={{ fontWeight: 700, fontSize: '0.95rem' }}>{place.distance}</div>
                  </div>
                ))}
              </div>
            </div>
          )}

          {/* Price History */}
          {priceHistory.length > 0 && (
            <div style={{ marginBottom: 32 }}>
              <h3 style={{ fontSize: '1.25rem', marginBottom: 16, fontWeight: 700 }}>Price History</h3>
              <div style={{ display: 'flex', flexDirection: 'column' }}>
                {priceHistory.map((hist, idx) => {
                  const prev = priceHistory[idx + 1];
                  const diff = prev ? hist.price - prev.price : 0;
                  const isUp = diff > 0;
                  return (
                    <div key={idx} style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', padding: '12px 0', borderBottom: '1px solid var(--color-surface-2)' }}>
                      <div>
                        <div style={{ fontWeight: 600, fontSize: '1.05rem' }}>{formatPrice(hist.price, hist.currency)}</div>
                        <div style={{ color: 'var(--color-text-muted)', fontSize: '0.85rem' }}>{new Date(hist.recorded_at).toLocaleDateString('en-US', { year: 'numeric', month: 'short', day: 'numeric' })}</div>
                      </div>
                      {prev && (
                        <div style={{ display: 'flex', alignItems: 'center', color: isUp ? 'var(--color-danger)' : 'var(--color-success)', fontWeight: 700 }}>
                          {isUp ? <ArrowUp size={16} style={{ marginRight: 4 }} /> : <ArrowDown size={16} style={{ marginRight: 4 }} />}
                          {formatPrice(Math.abs(diff), hist.currency)}
                        </div>
                      )}
                    </div>
                  );
                })}
              </div>
            </div>
          )}

          {/* Similar Properties */}
          {property.similar_properties && property.similar_properties.length > 0 && (
            <div style={{ marginBottom: 32 }}>
              <h3 style={{ fontSize: '1.25rem', marginBottom: 16, fontWeight: 700 }}>Similar Properties</h3>
              <div style={{ display: 'flex', gap: 16, overflowX: 'auto', paddingBottom: 16, margin: '0 -24px', paddingLeft: 24, paddingRight: 24 }} className="hide-scrollbar">
                {property.similar_properties.map(sim => {
                  const simThumb = sim.gallery?.[0]?.thumbnail_url ?? sim.gallery?.[0]?.preview_url ?? sim.gallery?.[0]?.url;
                  return (
                    <div key={sim.id} className="property-card" style={{ width: 240, flexShrink: 0, position: 'relative' }} onClick={() => navigate(`/properties/${sim.id}`)}>
                      <div className="property-card-image">
                        {simThumb ? (
                          <img src={simThumb} alt={sim.title} loading="lazy" />
                        ) : (
                          <div style={{ width: '100%', height: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center', background: 'var(--color-surface-2)', color: 'var(--color-text-faint)', fontSize: '2.5rem' }}>🏠</div>
                        )}
                        <div className="property-card-badge">
                          <span className={`badge ${sim.category === 'rent' ? 'badge-info' : 'badge-primary'}`}>
                            {sim.category === 'rent' ? 'For Rent' : 'For Sale'}
                          </span>
                        </div>
                      </div>
                      <div className="property-card-body">
                        <div className="property-card-price">{formatPrice(sim.price, sim.currency)}{sim.category === 'rent' ? ' / month' : ''}</div>
                        <div className="property-card-title">{sim.title}</div>
                        {(sim.city || sim.state) && (
                          <div className="property-card-location">
                            <MapPin size={13} /> {[sim.city, sim.state].filter(Boolean).join(', ')}
                          </div>
                        )}
                      </div>
                    </div>
                  );
                })}
              </div>
            </div>
          )}

        </div>
      </div>

      {/* Fixed Bottom Action Bar */}
      <div style={{
        position: 'fixed', bottom: 0, left: 0, right: 0, zIndex: 100,
        background: 'var(--color-surface)', borderTop: '1px solid var(--color-surface-2)',
        padding: '16px 20px', paddingBottom: 'calc(16px + env(safe-area-inset-bottom))',
        boxShadow: '0 -4px 12px rgba(0,0,0,0.05)'
      }}>
        <div style={{ maxWidth: 800, margin: '0 auto', display: 'flex', gap: 12 }}>
          <button
            onClick={() => toggleFav()}
            style={{
              width: 54, height: 54, display: 'flex', alignItems: 'center', justifyContent: 'center',
              borderRadius: 14, border: `1.5px solid ${isFav ? 'var(--color-danger)' : 'var(--color-outline)'}`,
              background: 'transparent', cursor: 'pointer', flexShrink: 0, transition: 'all 0.2s'
            }}
            aria-label="Toggle favorite"
          >
            <Heart size={24} color={isFav ? 'var(--color-danger)' : 'var(--color-text)'} fill={isFav ? 'currentColor' : 'none'} />
          </button>

          <div style={{ flex: 1, position: 'relative' }}>
            {showInquiry ? (
              <div style={{ position: 'absolute', bottom: '100%', left: 0, right: 0, background: 'var(--color-surface)', padding: 20, borderRadius: '24px 24px 0 0', boxShadow: '0 -10px 40px rgba(0,0,0,0.15)', border: '1px solid var(--color-surface-2)', borderBottom: 'none' }}>
                <label>Enquiry type <select disabled={isSending} value={requestViewing ? 'viewing' : 'message'}
                  onChange={(event) => setRequestViewing(event.target.value === 'viewing')}>
                  <option value="message">Message the owner</option>
                  <option value="viewing">Request a free viewing</option>
                </select></label>
                {requestViewing && <label>Preferred time in your time zone
                  <input className="form-control" type="datetime-local" value={visitTime} disabled={isSending}
                    onChange={(event) => setVisitTime(event.target.value)} />
                </label>}
                <textarea
                  className="form-control"
                  rows={4}
                  aria-label={requestViewing ? 'Optional viewing notes' : 'Message to the owner'}
                  maxLength={1000}
                  placeholder={requestViewing ? 'Optional viewing notes' : `Tell the owner what interests you about "${property.title}"...`}
                  value={inquiryMsg}
                  onChange={(e) => setInquiryMsg(e.target.value)}
                  style={{ resize: 'none', marginBottom: 16, borderRadius: 12 }}
                />
                <div style={{ display: 'flex', gap: 12 }}>
                  <button className="btn btn-ghost" style={{ flex: 1 }} onClick={() => setShowInquiry(false)}>Cancel</button>
                  <button
                    className="btn btn-primary"
                    style={{ flex: 1 }}
                    disabled={isSending || (requestViewing ? !visitTime : !inquiryMsg.trim())}
                    onClick={() => sendInquiry()}
                  >
                    {isSending ? 'Sending...' : requestViewing ? 'Request viewing' : 'Send'}
                  </button>
                </div>
              </div>
            ) : (
              <button
                className="btn btn-primary"
                style={{ width: '100%', height: 54, fontSize: '1.1rem', borderRadius: 14, fontWeight: 600 }}
                onClick={() => {
                  if (!isAuthenticated()) {
                    navigate('/auth/login');
                    return;
                  }
                  setShowInquiry(true);
                }}
              >
                {isAuthenticated() ? 'Contact Owner' : 'Sign in to Contact'}
              </button>
            )}
          </div>
        </div>
      </div>

      <style>{`
        .hide-scrollbar::-webkit-scrollbar { display: none; }
        .hide-scrollbar { -ms-overflow-style: none; scrollbar-width: none; }

        @keyframes slideUp {
          from { transform: translateY(100%); opacity: 0; }
          to { transform: translateY(0); opacity: 1; }
        }
      `}</style>
    </div>
  );
}
