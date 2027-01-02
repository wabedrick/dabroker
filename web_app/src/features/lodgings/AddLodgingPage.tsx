import React from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import { ArrowLeft, Loader2, Plus, Trash2 } from 'lucide-react';
import { lodgingsApi } from '@/api/lodgings';
import { roomsApi } from '@/api/rooms';
import LocationPicker, { type Point } from '@/components/forms/LocationPicker';
import OrganizationChoice from '@/components/forms/OrganizationChoice';
import PhotoEditor from '@/components/forms/PhotoEditor';
import { useGoBack } from '@/components/ui/PageHeader';
import { ErrorState, RowsLoading } from '@/components/ui/States';
import { savePhotos, type FormPhoto } from '@/lib/listingPhotos';
import { mapPoint } from '@/lib/mapCoordinates';
import { extractApiError } from '@/lib/utils';
import toast from 'react-hot-toast';
import api from '@/lib/axios';
import { amenityIcon, lodgingAmenities, lodgingTypes } from './lodgingOptions';
import { saveLodging, type HostRoom, type SaveProgress } from './saveLodging';

// ─── Step definitions ─────────────────────────────────────────────
const STEPS = [
  { num: 1, title: "What kind of place?", sub: "Choose the category that best describes your property." },
  { num: 2, title: "Where's it located?", sub: "Provide the location guests will see on your listing." },
  { num: 3, title: "What do you offer?", sub: "Let guests know what amenities are available." },
  { num: 4, title: "Add some photos", sub: "Great photos help guests imagine staying at your place. 5+ photos recommended." },
  { num: 5, title: "Finish up & set your price", sub: "Give your place a catchy name and set a competitive price." },
];

export default function AddLodgingPage() {
  const { id } = useParams<{ id?: string }>();
  const navigate = useNavigate();
  const exit = useGoBack('/host/lodgings');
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
  const [photos, setPhotos] = React.useState<FormPhoto[]>([]);
  const [point, setPoint] = React.useState<Point | null>(null);
  const [organization, setOrganization] = React.useState('');
  const [name, setName] = React.useState('');
  const [description, setDescription] = React.useState('');
  const [pricePerNight, setPricePerNight] = React.useState('');
  const [rooms, setRooms] = React.useState<HostRoom[]>([]);
  const [removedRooms, setRemovedRooms] = React.useState<string[]>([]);
  const [currency, setCurrency] = React.useState('');
  const [maxGuests, setMaxGuests] = React.useState('1');
  const [totalRooms, setTotalRooms] = React.useState('1');
  const [checkInTime, setCheckInTime] = React.useState('14:00');
  const progressRef = React.useRef<SaveProgress>({ id, roomIds: new Map(), removed: new Set() });
  const requestId = React.useRef<string>(crypto.randomUUID());
  const sentPhotos = React.useRef(new Map<string, string>());
  const savingRef = React.useRef(false);

  // Load existing for edit mode
  const { data: existing, isError, error, refetch } = useQuery({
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

  React.useEffect(() => {
    if (existing) {
      setType(existing.type === 'guesthouse' ? 'guest_house' : existing.type ?? 'hotel');
      setAddress(existing.address ?? '');
      setCity(existing.city ?? '');
      setState(existing.state ?? '');
      setCountry(existing.country ?? 'Uganda');
      setAmenities(existing.amenities ?? []);
      setPhotos((existing.media ?? []).map((photo) => ({ key: String(photo.id), url: photo.url })));
      setPoint(mapPoint(existing.latitude, existing.longitude));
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
          photos: (savedId) => savePhotos({
            remove: (photo) => lodgingsApi.deleteMedia(savedId, photo),
            upload: (file, key) => lodgingsApi.addMedia(savedId, file, key),
            order: (ids) => lodgingsApi.orderMedia(savedId, ids),
          }, (existing?.media ?? []).map((photo) => String(photo.id)), photos, sentPhotos.current),
          room: (savedId, roomId, data) => roomsApi.save('lodging', savedId, roomId, data).then((room) => String(room.id)),
          removeRoom: async (savedId, roomId) => { await roomsApi.remove('lodging', savedId, roomId); },
        }, progressRef.current, {
          title: name.trim(), type, description, address, city, state, country,
          currency, price_per_night: pricePerNight, max_guests: Number(maxGuests), total_rooms: Number(totalRooms), check_in_time: checkInTime, amenities,
          latitude: point?.lat ?? null, longitude: point?.lng ?? null,
          ...(isEdit ? {} : { client_request_id: requestId.current, ...(organization ? { organization } : {}) }),
        }, rooms, removedRooms);
      } finally { savingRef.current = false; }
    },
    onSuccess: savedId => { if (savedId) { queryClient.invalidateQueries({ queryKey: ['host-lodgings'] }); queryClient.invalidateQueries({ queryKey: ['host-lodging-edit', savedId] }); toast.success('Listing saved. Publication requires approval.'); navigate('/host/lodgings'); } },
    onError: err => toast.error(`${extractApiError(err)}${progressRef.current.id ? ' Your listing is saved; retry to finish remaining changes.' : ''}`),
  });

  function toggleAmenity(a: string) {
    setAmenities(prev => prev.includes(a) ? prev.filter(x => x !== a) : [...prev, a]);
  }

  function canGoNext(): boolean {
    if (step === 1) return lodgingTypes.some(option => option.value === type);
    if (step === 2) return Boolean(city.trim()) && (isEdit || Boolean(marketCode && currency));
    if (step === 3) return true; // amenities optional
    if (step === 4) return photos.length > 0;
    if (step === 5) return Boolean(name.trim() && description.trim() && currency && pricePerNight) && Number(pricePerNight) >= 0 &&
      Number.isInteger(Number(maxGuests)) && Number(maxGuests) > 0 && Number.isInteger(Number(totalRooms)) && Number(totalRooms) > 0 && Boolean(checkInTime) &&
      rooms.every(r => r.name.trim() && r.price !== '' && Number(r.price) >= 0 && Number.isInteger(Number(r.capacity)) && Number(r.capacity) > 0);
    return true;
  }

  const progress = (step / TOTAL_STEPS) * 100;
  const stepInfo = STEPS[step - 1];

  if (isEdit && !existing) return <div className="page-content"><div className="container narrow" style={{ paddingTop: 24 }}>
    {isError ? <ErrorState title="We could not load your listing" error={error} retry={() => void refetch()} /> : <RowsLoading />}</div></div>;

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
            <button type="button" className="icon-btn" aria-label="Back" onClick={() => { if (step === 1) exit(); else setStep(s => s - 1); }}>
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
              <><div className="type-picker-grid">
                {lodgingTypes.map(({ value, label, icon: Icon, text }) => (
                  <button key={value} type="button" aria-pressed={type === value} className={`type-picker-card${type === value ? ' selected' : ''}`} onClick={() => setType(value)}>
                    <Icon size={26} aria-hidden="true" />
                    <span className="type-picker-card-label">{label}</span>
                    <span className="small muted">{text}</span>
                  </button>
                ))}
              </div>
              {!isEdit && <OrganizationChoice value={organization} onChange={setOrganization} />}</>
            )}

            {/* ── Step 2: Location ── */}
            {step === 2 && (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 16, marginBottom: 32 }}>
                <div className="form-group">
                  <label className="form-label" htmlFor="lodging-field-1">Street Address</label>
                  <input id="lodging-field-1" className="form-control" placeholder="e.g. Plot 15 Kampala Road" value={address} onChange={e => setAddress(e.target.value)} />
                </div>
                <div className="field-grid">
                  <div className="form-group">
                    <label className="form-label" htmlFor="lodging-field-2">City *</label>
                    <input id="lodging-field-2" className="form-control" placeholder="e.g. Kampala" value={city} onChange={e => setCity(e.target.value)} />
                  </div>
                  <div className="form-group">
                    <label className="form-label" htmlFor="lodging-field-3">State / Region</label>
                    <input id="lodging-field-3" className="form-control" placeholder="e.g. Central" value={state} onChange={e => setState(e.target.value)} />
                  </div>
                </div>
                <div className="form-group">
                  <label className="form-label" htmlFor="lodging-field-4">Country</label>
                  <select id="lodging-field-4" className="form-control" value={country} onChange={e => { setCountry(e.target.value); if (!isEdit) setCurrency(''); }}>
                    {!countries.some(c => c.name === country) && <option value={country}>{country}</option>}
                    {countries.map(c => <option key={c.code} value={c.name}>{c.name}</option>)}
                  </select>
                  {countriesFailed && <button type="button" className="text-button" onClick={() => retryCountries()}>Could not load countries. Retry</button>}
                  {marketFailed && <button type="button" className="text-button" onClick={() => retryMarket()}>Could not load currency. Retry</button>}
                </div>
                <LocationPicker value={point} onChange={setPoint} />
                <p className="notice">Your address and pin appear on the listing. Do not include private access codes.</p>
              </div>
            )}

            {/* ── Step 3: Amenities ── */}
            {step === 3 && (
              <div className="amenity-check-grid">
                {[...lodgingAmenities, ...amenities.filter((name) => !lodgingAmenities.includes(name))].map((name) => {
                  const Icon = amenityIcon(name);
                  return (
                    <button key={name} type="button" aria-pressed={amenities.includes(name)} className={`amenity-check-card${amenities.includes(name) ? ' checked' : ''}`} onClick={() => toggleAmenity(name)}>
                      <Icon size={20} aria-hidden="true" /><span className="amenity-check-card-label">{name}</span>
                    </button>
                  );
                })}
              </div>
            )}

            {/* ── Step 4: Photos ── */}
            {step === 4 && (
              <PhotoEditor photos={photos} onChange={setPhotos} />
            )}

            {/* ── Step 5: Name + Price + Rooms ── */}
            {step === 5 && (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 20, marginBottom: 32 }}>
                <div className="form-group">
                  <label className="form-label" htmlFor="lodging-field-5">Name your place *</label>
                  <input id="lodging-field-5"
                    className="form-control"
                    placeholder="e.g. Grand Horizon Hotel & Spa"
                    value={name}
                    onChange={e => setName(e.target.value)}
                    style={{ fontSize: '1rem' }}
                  />
                  <small style={{ fontSize: '0.78rem', color: 'var(--color-text-muted)' }}>Keep it short and memorable</small>
                </div>

                <div className="form-group">
                  <label className="form-label" htmlFor="lodging-field-6">Description *</label>
                  <textarea id="lodging-field-6"
                    className="form-control"
                    rows={4}
                    placeholder="Describe what makes your place special…"
                    style={{ resize: 'vertical' }}
                    value={description}
                    onChange={e => setDescription(e.target.value)}
                  />
                </div>

                <div className="form-group">
                  <label className="form-label" htmlFor="lodging-field-7">Base price per night ({currency || 'loading currency'}) *</label>
                  <div>
                    <input id="lodging-field-7"
                      type="number"
                      inputMode="decimal"
                      className="form-control"
                      placeholder="0"
                      value={pricePerNight}
                      onChange={e => setPricePerNight(e.target.value)}
                      min={0}
                    />
                  </div>
                </div>

                {/* Rooms */}
                <div className="form-group">
                  <label className="form-label" htmlFor="lodging-field-8">Guests per room *</label>
                  <input id="lodging-field-8" type="number" min={1} step={1} className="form-control" value={maxGuests} onChange={e => setMaxGuests(e.target.value)} />
                </div>
                <div className="form-group">
                  <label className="form-label" htmlFor="lodging-field-9">Number of rooms *</label>
                  <input id="lodging-field-9" type="number" min={1} step={1} className="form-control" value={totalRooms} onChange={e => setTotalRooms(e.target.value)} />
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
                      No room types yet. Every room has the base price.
                    </div>
                  ) : (
                    <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
                      {rooms.map((room, i) => (
                        <div key={i} style={{ padding: 16, background: 'var(--color-surface-2)', borderRadius: 'var(--radius-md)', position: 'relative' }}>
                          <button
                            type="button"
                            className="icon-btn"
                            aria-label={`Remove room ${i + 1}`}
                            style={{ position: 'absolute', top: 10, right: 10, color: 'var(--color-danger)' }}
                            onClick={() => { if (room.id) setRemovedRooms(prev => [...prev, room.id!]); setRooms(prev => prev.filter((_, j) => j !== i)); }}
                          >
                            <Trash2 size={15} />
                          </button>
                          <h4 style={{ marginBottom: 12, fontSize: '0.88rem' }}>Room {i + 1}</h4>
                          <div className="field-grid">
                            <div className="form-group">
                              <label className="form-label" htmlFor={`room-nam-${i}`}>Name</label>
                              <input id={`room-nam-${i}`} className="form-control" placeholder="e.g. Deluxe" value={room.name} onChange={e => setRooms(prev => prev.map((r, j) => j === i ? { ...r, name: e.target.value } : r))} />
                            </div>
                            <div className="form-group">
                              <label className="form-label" htmlFor={`room-cap-${i}`}>Capacity</label>
                              <input id={`room-cap-${i}`} type="number" className="form-control" placeholder="2" value={room.capacity} onChange={e => setRooms(prev => prev.map((r, j) => j === i ? { ...r, capacity: e.target.value } : r))} />
                            </div>
                            <div className="form-group">
                              <label className="form-label" htmlFor={`room-pri-${i}`}>Price/night</label>
                              <input id={`room-pri-${i}`} type="number" className="form-control" placeholder="0" value={room.price} onChange={e => setRooms(prev => prev.map((r, j) => j === i ? { ...r, price: e.target.value } : r))} />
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
          onClick={() => { if (step === 1) exit(); else setStep(s => s - 1); }}
        >
          {step === 1 ? 'Exit' : 'Back'}
        </button>

        <div className="wizard-dots" aria-hidden="true">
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
            Next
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
