import React from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import { ArrowLeft, Loader2, Upload, X, Plus, Trash2 } from 'lucide-react';
import { lodgingsApi } from '@/api/lodgings';
import { extractApiError } from '@/lib/utils';
import toast from 'react-hot-toast';
import api from '@/lib/axios';
import { saveLodging, type HostRoom, type SaveProgress } from './saveLodging';

// ─── Step definitions ─────────────────────────────────────────────
const STEPS = [
  { num: 1, title: "What kind of place?", sub: "Choose the category that best describes your property." },
  { num: 2, title: "Where's it located?", sub: "Provide the location guests will see on your listing." },
  { num: 3, title: "What do you offer?", sub: "Let guests know what amenities are available." },
  { num: 4, title: "Add some photos", sub: "Great photos help guests imagine staying at your place. 5+ photos recommended." },
  { num: 5, title: "Finish up & set your price", sub: "Give your place a catchy name and set a competitive price." },
];

const LODGING_TYPES = [
  { id: 'hotel',       label: 'Hotel',       icon: '🏨', desc: 'Full service hotel' },
  { id: 'resort',      label: 'Resort',      icon: '🌴', desc: 'Beach or mountain resort' },
  { id: 'lodge',       label: 'Lodge',       icon: '🏕️', desc: 'Nature or game lodge' },
  { id: 'cabin',       label: 'Cabin',       icon: '🏡', desc: 'Private cabin' },
  { id: 'campsite',    label: 'Camping',     icon: '⛺', desc: 'Tent or cabin camping' },
  { id: 'bnb',         label: 'B&B',         icon: '☕', desc: 'Bed and breakfast' },
  { id: 'villa',       label: 'Villa',       icon: '🏡', desc: 'Private villa or house' },
  { id: 'guest_house', label: 'Guesthouse',  icon: '🏠', desc: 'Small guesthouse or B&B' },
];

const AMENITY_OPTIONS = [
  { label: 'WiFi',            icon: '📶' },
  { label: 'Pool',            icon: '🏊' },
  { label: 'Spa',             icon: '🛁' },
  { label: 'Restaurant',      icon: '🍽️' },
  { label: 'Gym',             icon: '🏋️' },
  { label: 'Parking',         icon: '🅿️' },
  { label: 'Room Service',    icon: '🛎️' },
  { label: 'Bar',             icon: '🍸' },
  { label: 'Air Conditioning',icon: '❄️' },
  { label: 'Kitchen',         icon: '🍳' },
  { label: 'TV',              icon: '📺' },
  { label: 'Laundry',         icon: '🧺' },
  { label: 'Pet Friendly',    icon: '🐾' },
  { label: 'Airport Shuttle', icon: '🚐' },
  { label: '24h Security',    icon: '🔐' },
  { label: 'Generator',       icon: '⚡' },
];

export default function AddLodgingPage() {
  const { id } = useParams<{ id?: string }>();
  const navigate = useNavigate();
  const queryClient = useQueryClient();
  const isEdit = Boolean(id);

  // Wizard state
  const [step, setStep] = React.useState(1);
  const TOTAL_STEPS = STEPS.length;

  // Form data across steps
  const [type, setType] = React.useState('hotel');
  const [address, setAddress] = React.useState('');
  const [city, setCity] = React.useState('');
  const [state, setState] = React.useState('');
  const [country, setCountry] = React.useState('Uganda');
  const [amenities, setAmenities] = React.useState<string[]>([]);
  const [files, setFiles] = React.useState<File[]>([]);
  const [existingMedia, setExistingMedia] = React.useState<{ id: number; url: string }[]>([]);
  const [name, setName] = React.useState('');
  const [description, setDescription] = React.useState('');
  const [pricePerNight, setPricePerNight] = React.useState('');
  const [rooms, setRooms] = React.useState<HostRoom[]>([]);
  const [removedRooms, setRemovedRooms] = React.useState<string[]>([]);
  const [currency, setCurrency] = React.useState('');
  const [maxGuests, setMaxGuests] = React.useState('1');
  const [totalRooms, setTotalRooms] = React.useState('1');
  const [checkInTime, setCheckInTime] = React.useState('14:00');
  const progressRef = React.useRef<SaveProgress>({ id, uploaded: new Set(), roomIds: new Map(), removed: new Set() });
  const savingRef = React.useRef(false);
  const fileInputRef = React.useRef<HTMLInputElement>(null);

  // Load existing for edit mode
  const { data: existing, isLoading, isError, refetch } = useQuery({
    queryKey: ['host-lodging-edit', id],
    queryFn: () => lodgingsApi.hostShow(id!).then(r => r.data.data),
    enabled: isEdit,
    refetchOnWindowFocus: false,
  });

  const { data: countries = [], isError: countriesFailed, refetch: retryCountries } = useQuery({
    queryKey: ['marketplace-countries'],
    queryFn: () => api.get<{ data: { code: string; name: string }[] }>('/marketplace/countries').then(r => r.data.data),
  });
  const marketCode = countries.find(c => c.name === country || c.code === country)?.code;
  const { data: market, isError: marketFailed, refetch: retryMarket } = useQuery({
    queryKey: ['lodging-market', marketCode],
    queryFn: () => api.get(`/marketplace/catalog/${marketCode}`).then(r => r.data.data.country as { currency: string }),
    enabled: Boolean(marketCode),
  });
  React.useEffect(() => { if (!isEdit && market) setCurrency(market.currency); }, [isEdit, market]);
  const previews = React.useMemo(() => files.map(file => URL.createObjectURL(file)), [files]);
  React.useEffect(() => () => previews.forEach(url => URL.revokeObjectURL(url)), [previews]);

  React.useEffect(() => {
    if (existing) {
      setType(existing.type === 'guesthouse' ? 'guest_house' : existing.type ?? 'hotel');
      setAddress(existing.address ?? '');
      setCity(existing.city ?? '');
      setState(existing.state ?? '');
      setCountry(existing.country ?? 'Uganda');
      setAmenities(existing.amenities ?? []);
      setExistingMedia((existing.media ?? []).filter((media): media is typeof media & { url: string } => Boolean(media.url)));
      setName(existing.title ?? '');
      setDescription(existing.description ?? '');
      setPricePerNight(existing.price_per_night != null ? String(existing.price_per_night) : '');
      setCurrency(existing.currency ?? '');
      setMaxGuests(String(existing.max_guests));
      setTotalRooms(String(existing.total_rooms));
      setCheckInTime(existing.check_in_time ?? '14:00');
      setRooms((existing.rooms ?? []).map(r => ({ id: String(r.id), name: r.name, capacity: String(r.capacity ?? 1), price: String(r.price ?? '') })));
    }
  }, [existing]);

  const { mutate, isPending } = useMutation({
    mutationFn: async () => {
      if (savingRef.current) return;
      savingRef.current = true;
      try {
        return await saveLodging({
          save: (savedId, data) => lodgingsApi.saveHost(savedId, data).then(r => r.data.data.id),
          upload: async (savedId, file) => { const form = new FormData(); form.append('file', file); await lodgingsApi.addMedia(savedId, form); },
          room: (savedId, roomId, data) => (roomId ? lodgingsApi.updateRoom(savedId, roomId, data) : lodgingsApi.createRoom(savedId, data)).then(r => r.data.data.id),
          removeRoom: async (savedId, roomId) => { await lodgingsApi.deleteRoom(savedId, roomId); },
        }, progressRef.current, {
          title: name.trim(), type, description, address, city, state, country,
          currency, price_per_night: pricePerNight, max_guests: Number(maxGuests), total_rooms: Number(totalRooms), check_in_time: checkInTime, amenities,
        }, files, rooms, removedRooms);
      } finally { savingRef.current = false; }
    },
    onSuccess: savedId => { if (savedId) { queryClient.invalidateQueries({ queryKey: ['host-lodgings'] }); queryClient.invalidateQueries({ queryKey: ['host-lodging-edit', savedId] }); toast.success('Listing saved. Publication requires approval.'); navigate('/host/lodgings'); } },
    onError: err => toast.error(`${extractApiError(err)}${progressRef.current.id ? ' Your listing is saved; retry to finish remaining changes.' : ''}`),
  });

  function toggleAmenity(a: string) {
    setAmenities(prev => prev.includes(a) ? prev.filter(x => x !== a) : [...prev, a]);
  }

  function handleFiles(fl: FileList | null) {
    if (!fl) return;
    const incoming = Array.from(fl);
    if (incoming.some(file => !['image/jpeg', 'image/png', 'image/webp'].includes(file.type) || file.size > 10 * 1024 * 1024)) {
      toast.error('Choose JPG, PNG or WebP photos up to 10MB each.');
      return;
    }
    setFiles(prev => [...prev, ...incoming]);
  }

  function canGoNext(): boolean {
    if (step === 1) return LODGING_TYPES.some(option => option.id === type);
    if (step === 2) return Boolean(city.trim()) && (isEdit || Boolean(marketCode && currency));
    if (step === 3) return true; // amenities optional
    if (step === 4) return files.length > 0 || existingMedia.length > 0;
    if (step === 5) return Boolean(name.trim() && description.trim() && currency && pricePerNight) && Number(pricePerNight) >= 0 &&
      Number.isInteger(Number(maxGuests)) && Number(maxGuests) > 0 && Number.isInteger(Number(totalRooms)) && Number(totalRooms) > 0 && Boolean(checkInTime) &&
      rooms.every(r => r.name.trim() && r.price !== '' && Number(r.price) >= 0 && Number.isInteger(Number(r.capacity)) && Number(r.capacity) > 0);
    return true;
  }

  const progress = (step / TOTAL_STEPS) * 100;
  const stepInfo = STEPS[step - 1];

  if (isEdit && isLoading) return <p role="status">Loading your listing…</p>;
  if (isEdit && isError) return <div role="alert">Could not load this listing. <button onClick={() => refetch()}>Retry</button></div>;

  return (
    <div className="page-content page-enter" style={{ paddingBottom: 80 }}>
      {/* Progress bar */}
      <div className="wizard-progress-bar-wrap">
        <div className="wizard-progress-bar-fill" style={{ width: `${progress}%` }} />
      </div>

      <fieldset disabled={isPending} style={{ border: 0, padding: 0, margin: 0, minWidth: 0 }}>
      <div className="container">
        <div className="wizard-container">
          <div style={{ display: 'flex', alignItems: 'center', gap: 12, marginBottom: 32 }}>
            <button className="icon-btn" onClick={() => { if (step === 1) navigate(-1); else setStep(s => s - 1); }}>
              <ArrowLeft size={18} />
            </button>
            <span style={{ fontSize: '0.85rem', color: 'var(--color-text-muted)' }}>
              {isEdit ? 'Edit lodging' : 'List your place'} · Step {step} of {TOTAL_STEPS}
            </span>
          </div>

          <div className="wizard-step">
            <div className="wizard-step-num">Step {step} of {TOTAL_STEPS}</div>
            <h1 className="wizard-step-title">{stepInfo.title}</h1>
            <p className="wizard-step-sub">{stepInfo.sub}</p>

            {/* ── Step 1: Type picker ── */}
            {step === 1 && (
              <div className="type-picker-grid">
                {LODGING_TYPES.map(t => (
                  <div
                    key={t.id}
                    className={`type-picker-card${type === t.id ? ' selected' : ''}`}
                    onClick={() => setType(t.id)}
                  >
                    <div className="type-picker-card-icon">{t.icon}</div>
                    <div className="type-picker-card-label">{t.label}</div>
                    <div style={{ fontSize: '0.75rem', color: 'var(--color-text-muted)' }}>{t.desc}</div>
                  </div>
                ))}
              </div>
            )}

            {/* ── Step 2: Location ── */}
            {step === 2 && (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 16, marginBottom: 32 }}>
                <div className="form-group">
                  <label className="form-label">Street Address</label>
                  <input className="form-control" placeholder="e.g. Plot 15 Kampala Road" value={address} onChange={e => setAddress(e.target.value)} />
                </div>
                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 16 }}>
                  <div className="form-group">
                    <label className="form-label">City *</label>
                    <input className="form-control" placeholder="e.g. Kampala" value={city} onChange={e => setCity(e.target.value)} />
                  </div>
                  <div className="form-group">
                    <label className="form-label">State / Region</label>
                    <input className="form-control" placeholder="e.g. Central" value={state} onChange={e => setState(e.target.value)} />
                  </div>
                </div>
                <div className="form-group">
                  <label className="form-label">Country</label>
                  <select className="form-control" value={country} onChange={e => { setCountry(e.target.value); if (!isEdit) setCurrency(''); }}>
                    {!countries.some(c => c.name === country) && <option value={country}>{country}</option>}
                    {countries.map(c => <option key={c.code} value={c.name}>{c.name}</option>)}
                  </select>
                  {countriesFailed && <button onClick={() => retryCountries()}>Could not load countries. Retry</button>}
                  {marketFailed && <button onClick={() => retryMarket()}>Could not load currency. Retry</button>}
                </div>
                <div style={{ padding: 16, background: 'var(--color-surface-2)', borderRadius: 'var(--radius-md)', fontSize: '0.85rem', color: 'var(--color-text-muted)' }}>
                  Your address will appear on the listing. Do not include private access codes.
                </div>
              </div>
            )}

            {/* ── Step 3: Amenities ── */}
            {step === 3 && (
              <div className="amenity-check-grid">
                {AMENITY_OPTIONS.map(a => (
                  <div
                    key={a.label}
                    className={`amenity-check-card${amenities.includes(a.label) ? ' checked' : ''}`}
                    onClick={() => toggleAmenity(a.label)}
                  >
                    <span className="amenity-check-card-icon">{a.icon}</span>
                    <span className="amenity-check-card-label">{a.label}</span>
                  </div>
                ))}
              </div>
            )}

            {/* ── Step 4: Photos ── */}
            {step === 4 && (
              <div style={{ marginBottom: 32 }}>
                <div
                  style={{ border: '2px dashed var(--color-border)', borderRadius: 'var(--radius-xl)', padding: '48px 24px', textAlign: 'center', cursor: 'pointer', transition: 'border-color 0.2s', marginBottom: 16 }}
                  onClick={() => fileInputRef.current?.click()}
                  onDragOver={e => e.preventDefault()}
                  onDrop={e => { e.preventDefault(); handleFiles(e.dataTransfer.files); }}
                  onMouseEnter={e => (e.currentTarget.style.borderColor = 'var(--color-primary)')}
                  onMouseLeave={e => (e.currentTarget.style.borderColor = 'var(--color-border)')}
                >
                  <div style={{ fontSize: '3rem', marginBottom: 12 }}>📸</div>
                  <p style={{ fontWeight: 700, marginBottom: 4, color: 'var(--color-text)' }}>Drag and drop photos</p>
                  <p style={{ fontSize: '0.85rem' }}>or click to browse · JPG, PNG, WebP up to 10MB each</p>
                  <input ref={fileInputRef} type="file" accept="image/*" multiple style={{ display: 'none' }} onChange={e => handleFiles(e.target.files)} />
                </div>

                {/* Existing media (edit mode) */}
                {existingMedia.length > 0 && (
                  <div style={{ marginBottom: 12 }}>
                    <div style={{ fontSize: '0.82rem', fontWeight: 600, color: 'var(--color-text-muted)', marginBottom: 8 }}>Current photos</div>
                    <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(100px, 1fr))', gap: 8 }}>
                      {existingMedia.map(m => (
                        <div key={m.id} style={{ position: 'relative', aspectRatio: '1', borderRadius: 8, overflow: 'hidden' }}>
                          <img src={m.url} alt="" style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
                        </div>
                      ))}
                    </div>
                  </div>
                )}

                {/* New files preview */}
                {files.length > 0 && (
                  <div>
                    <div style={{ fontSize: '0.82rem', fontWeight: 600, color: 'var(--color-text-muted)', marginBottom: 8 }}>New photos ({files.length})</div>
                    <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(100px, 1fr))', gap: 8 }}>
                      {files.map((f, i) => (
                        <div key={i} style={{ position: 'relative', aspectRatio: '1', borderRadius: 8, overflow: 'hidden', background: 'var(--color-surface-2)' }}>
                          <img src={previews[i]} alt={f.name} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
                          <button
                            type="button"
                            disabled={progressRef.current.uploaded.has(f)}
                            title={progressRef.current.uploaded.has(f) ? 'This photo has already been saved' : 'Remove selected photo'}
                            style={{ position: 'absolute', top: 4, right: 4, width: 22, height: 22, borderRadius: '50%', background: 'rgba(0,0,0,0.65)', border: 'none', color: '#fff', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center' }}
                            onClick={() => setFiles(prev => prev.filter((_, j) => j !== i))}
                          >
                            <X size={12} />
                          </button>
                        </div>
                      ))}
                    </div>
                  </div>
                )}
              </div>
            )}

            {/* ── Step 5: Name + Price + Rooms ── */}
            {step === 5 && (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 20, marginBottom: 32 }}>
                <div className="form-group">
                  <label className="form-label">Name your place *</label>
                  <input
                    className="form-control"
                    placeholder="e.g. Grand Horizon Hotel & Spa"
                    value={name}
                    onChange={e => setName(e.target.value)}
                    style={{ fontSize: '1rem' }}
                  />
                  <small style={{ fontSize: '0.78rem', color: 'var(--color-text-muted)' }}>Keep it short and memorable</small>
                </div>

                <div className="form-group">
                  <label className="form-label">Description *</label>
                  <textarea
                    className="form-control"
                    rows={4}
                    placeholder="Describe what makes your place special…"
                    style={{ resize: 'vertical' }}
                    value={description}
                    onChange={e => setDescription(e.target.value)}
                  />
                </div>

                <div className="form-group">
                  <label className="form-label">Base price per night ({currency || 'loading currency'}) *</label>
                  <div className="input-wrapper">
                    <input
                      type="number"
                      className="form-control"
                      style={{ paddingLeft: 36 }}
                      placeholder="0"
                      value={pricePerNight}
                      onChange={e => setPricePerNight(e.target.value)}
                      min={0}
                    />
                  </div>
                </div>

                {/* Rooms */}
                <div className="form-group">
                  <label className="form-label">Maximum guests *</label>
                  <input type="number" min={1} step={1} className="form-control" value={maxGuests} onChange={e => setMaxGuests(e.target.value)} />
                </div>
                <div className="form-group">
                  <label className="form-label">Total rooms *</label>
                  <input type="number" min={1} step={1} className="form-control" value={totalRooms} onChange={e => setTotalRooms(e.target.value)} />
                </div>
                <div className="form-group">
                  <label className="form-label" htmlFor="check-in-time">Check-in from *</label>
                  <input id="check-in-time" type="time" required className="form-control" value={checkInTime} onChange={e => setCheckInTime(e.target.value)} />
                  <small>Local time. Refund deadlines and your payout are counted from it. Changes apply to bookings you confirm later.</small>
                </div>
                <div>
                  <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 12 }}>
                    <div style={{ fontWeight: 700 }}>Room types <span style={{ color: 'var(--color-text-muted)', fontWeight: 400, fontSize: '0.85rem' }}>(optional)</span></div>
                    <button type="button" className="btn btn-ghost btn-sm" onClick={() => setRooms(r => [...r, { name: '', capacity: '', price: '' }])}>
                      <Plus size={14} /> Add room
                    </button>
                  </div>
                  {rooms.length === 0 ? (
                    <div style={{ textAlign: 'center', padding: '20px 0', color: 'var(--color-text-muted)', fontSize: '0.88rem', background: 'var(--color-surface-2)', borderRadius: 'var(--radius-md)' }}>
                      No room types yet — guests can book the whole place
                    </div>
                  ) : (
                    <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
                      {rooms.map((room, i) => (
                        <div key={i} style={{ padding: 16, background: 'var(--color-surface-2)', borderRadius: 'var(--radius-md)', position: 'relative' }}>
                          <button
                            type="button"
                            className="icon-btn"
                            style={{ position: 'absolute', top: 10, right: 10, color: 'var(--color-danger)' }}
                            onClick={() => { if (room.id) setRemovedRooms(prev => [...prev, room.id!]); setRooms(prev => prev.filter((_, j) => j !== i)); }}
                          >
                            <Trash2 size={15} />
                          </button>
                          <h4 style={{ marginBottom: 12, fontSize: '0.88rem' }}>Room {i + 1}</h4>
                          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr 1fr', gap: 10 }}>
                            <div className="form-group">
                              <label className="form-label">Name</label>
                              <input className="form-control" placeholder="e.g. Deluxe" value={room.name} onChange={e => setRooms(prev => prev.map((r, j) => j === i ? { ...r, name: e.target.value } : r))} />
                            </div>
                            <div className="form-group">
                              <label className="form-label">Capacity</label>
                              <input type="number" className="form-control" placeholder="2" value={room.capacity} onChange={e => setRooms(prev => prev.map((r, j) => j === i ? { ...r, capacity: e.target.value } : r))} />
                            </div>
                            <div className="form-group">
                              <label className="form-label">Price/night</label>
                              <input type="number" className="form-control" placeholder="0" value={room.price} onChange={e => setRooms(prev => prev.map((r, j) => j === i ? { ...r, price: e.target.value } : r))} />
                            </div>
                          </div>
                        </div>
                      ))}
                    </div>
                  )}
                </div>
              </div>
            )}
          </div>
        </div>
      </div>

      {/* ── Wizard footer ── */}
      <div className="wizard-footer">
        <button
          className="btn btn-ghost"
          onClick={() => { if (step === 1) navigate(-1); else setStep(s => s - 1); }}
        >
          {step === 1 ? 'Exit' : '← Back'}
        </button>

        <div style={{ display: 'flex', gap: 4 }}>
          {Array.from({ length: TOTAL_STEPS }).map((_, i) => (
            <div key={i} style={{ width: 6, height: 6, borderRadius: '50%', background: i < step ? 'var(--color-text)' : 'var(--color-border)', transition: 'background 0.2s' }} />
          ))}
        </div>

        {step < TOTAL_STEPS ? (
          <button
            className="btn btn-primary"
            disabled={!canGoNext()}
            onClick={() => setStep(s => s + 1)}
          >
            Next →
          </button>
        ) : (
          <button
            className="btn btn-primary"
            disabled={isPending || !canGoNext()}
            onClick={() => mutate()}
            id="submit-lodging"
          >
            {isPending
              ? <><Loader2 size={16} style={{ animation: 'spin 0.7s linear infinite' }} /> Saving…</>
              : isEdit ? 'Update listing' : 'Submit listing for review'
            }
          </button>
        )}
      </div>
      </fieldset>
    </div>
  );
}
