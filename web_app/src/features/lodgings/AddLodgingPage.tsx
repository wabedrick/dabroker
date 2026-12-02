import React from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import { useQuery, useMutation } from '@tanstack/react-query';
import { ArrowLeft, Loader2, Upload, X, Plus, Trash2 } from 'lucide-react';
import { lodgingsApi } from '@/api/lodgings';
import { extractApiError } from '@/lib/utils';
import toast from 'react-hot-toast';

// ─── Step definitions ─────────────────────────────────────────────
const STEPS = [
  { num: 1, title: "What kind of place?", sub: "Choose the category that best describes your property." },
  { num: 2, title: "Where's it located?", sub: "Your exact address is only shared with guests after booking." },
  { num: 3, title: "What do you offer?", sub: "Let guests know what amenities are available." },
  { num: 4, title: "Add some photos", sub: "Great photos help guests imagine staying at your place. 5+ photos recommended." },
  { num: 5, title: "Finish up & set your price", sub: "Give your place a catchy name and set a competitive price." },
];

const LODGING_TYPES = [
  { id: 'hotel',       label: 'Hotel',       icon: '🏨', desc: 'Full service hotel' },
  { id: 'hostel',      label: 'Hostel',      icon: '🛏️', desc: 'Shared or dorm rooms' },
  { id: 'resort',      label: 'Resort',      icon: '🌴', desc: 'Beach or mountain resort' },
  { id: 'lodge',       label: 'Lodge',       icon: '🏕️', desc: 'Nature or game lodge' },
  { id: 'apartment',   label: 'Apartment',   icon: '🏢', desc: 'Entire apartment or flat' },
  { id: 'villa',       label: 'Villa',       icon: '🏡', desc: 'Private villa or house' },
  { id: 'guest_house', label: 'Guesthouse',  icon: '🏠', desc: 'Small guesthouse or B&B' },
  { id: 'campsite',    label: 'Camping',     icon: '⛺', desc: 'Tent or cabin camping' },
  { id: 'bnb',         label: 'B&B',         icon: '☕', desc: 'Bed and breakfast' },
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
  const [rooms, setRooms] = React.useState<{ name: string; capacity: string; price: string }[]>([]);
  const fileInputRef = React.useRef<HTMLInputElement>(null);

  // Load existing for edit mode
  const { data: existing } = useQuery({
    queryKey: ['lodging', id],
    queryFn: () => lodgingsApi.show(id!).then(r => r.data),
    enabled: isEdit,
  });

  React.useEffect(() => {
    if (existing) {
      setType(existing.type ?? 'hotel');
      setAddress(existing.address ?? '');
      setCity(existing.city ?? '');
      setState(existing.state ?? '');
      setCountry(existing.country ?? 'Uganda');
      setAmenities(existing.amenities ?? []);
      setExistingMedia((existing.media ?? []).filter((media): media is typeof media & { url: string } => Boolean(media.url)));
      setName(existing.title ?? '');
      setDescription(existing.description ?? '');
      setPricePerNight(existing.price_per_night ? String(existing.price_per_night) : '');
      setRooms((existing.rooms ?? []).map(r => ({ name: r.name, capacity: String(r.capacity ?? ''), price: String(r.price_per_night ?? '') })));
    }
  }, [existing]);

  const { mutate, isPending } = useMutation({
    mutationFn: () => {
      const form = new FormData();
      form.append('name', name);
      form.append('type', type);
      if (description) form.append('description', description);
      if (address) form.append('address', address);
      if (city) form.append('city', city);
      if (state) form.append('state', state);
      if (country) form.append('country', country);
      if (pricePerNight) form.append('price_per_night', pricePerNight);
      amenities.forEach(a => form.append('amenities[]', a));
      files.forEach(f => form.append('gallery[]', f));
      form.append('rooms', JSON.stringify(rooms.map(r => ({ name: r.name, capacity: Number(r.capacity) || undefined, price_per_night: Number(r.price) || undefined, currency: 'USD' }))));
      return isEdit
        ? lodgingsApi.update(id!, form).then(r => r.data)
        : lodgingsApi.create(form).then(r => r.data);
    },
    onSuccess: l => { toast.success(isEdit ? 'Lodging updated!' : 'Lodging listed! 🎉'); navigate(`/lodgings/${l.slug}`); },
    onError: err => toast.error(extractApiError(err)),
  });

  function toggleAmenity(a: string) {
    setAmenities(prev => prev.includes(a) ? prev.filter(x => x !== a) : [...prev, a]);
  }

  function handleFiles(fl: FileList | null) {
    if (!fl) return;
    setFiles(prev => [...prev, ...Array.from(fl)]);
  }

  function canGoNext(): boolean {
    if (step === 1) return Boolean(type);
    if (step === 2) return Boolean(city.trim());
    if (step === 3) return true; // amenities optional
    if (step === 4) return files.length > 0 || existingMedia.length > 0;
    if (step === 5) return Boolean(name.trim()) && Boolean(pricePerNight);
    return true;
  }

  const progress = (step / TOTAL_STEPS) * 100;
  const stepInfo = STEPS[step - 1];

  return (
    <div className="page-content page-enter" style={{ paddingBottom: 80 }}>
      {/* Progress bar */}
      <div className="wizard-progress-bar-wrap">
        <div className="wizard-progress-bar-fill" style={{ width: `${progress}%` }} />
      </div>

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
                  <input className="form-control" placeholder="e.g. Uganda" value={country} onChange={e => setCountry(e.target.value)} />
                </div>
                <div style={{ padding: 16, background: 'var(--color-surface-2)', borderRadius: 'var(--radius-md)', fontSize: '0.85rem', color: 'var(--color-text-muted)' }}>
                  🔒 Your exact address is only shared with guests after booking.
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
                          <img src={URL.createObjectURL(f)} alt={f.name} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
                          <button
                            type="button"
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
                  <label className="form-label">Description</label>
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
                  <label className="form-label">Base price per night (USD) *</label>
                  <div className="input-wrapper">
                    <span className="input-icon" style={{ fontWeight: 700, fontSize: '1rem' }}>$</span>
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
                            onClick={() => setRooms(prev => prev.filter((_, j) => j !== i))}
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
              ? <><Loader2 size={16} style={{ animation: 'spin 0.7s linear infinite' }} /> {isEdit ? 'Updating…' : 'Publishing…'}</>
              : isEdit ? 'Update listing' : '🎉 Publish listing'
            }
          </button>
        )}
      </div>
    </div>
  );
}
