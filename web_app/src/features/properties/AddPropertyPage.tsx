import { amenityOptions, cleanAmenities } from './propertyAmenities';
import { ugandaLand, minimumLandArea, landAreaGuidance } from './landPlotArea';
import React from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import { useForm } from 'react-hook-form';
import { zodResolver } from '@hookform/resolvers/zod';
import { z } from 'zod';
import { listingSchema as schema, PROPERTY_TYPES, ASSET_TYPES, listingFields, cleanMetadata, assetType, label, appendFormValue } from './propertyListingForm';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Loader2 } from 'lucide-react';
import { propertiesApi } from '@/api/properties';
import LocationPicker, { type Point } from '@/components/forms/LocationPicker';
import OrganizationChoice from '@/components/forms/OrganizationChoice';
import PhotoEditor from '@/components/forms/PhotoEditor';
import PageHeader, { useGoBack } from '@/components/ui/PageHeader';
import { ErrorState, RowsLoading } from '@/components/ui/States';
import { savePhotos, type FormPhoto } from '@/lib/listingPhotos';
import { mapPoint } from '@/lib/mapCoordinates';
import { extractApiError } from '@/lib/utils';
import toast from 'react-hot-toast';

type FormValues = z.output<typeof schema>;
type FormInput = z.input<typeof schema>;

const CURRENCIES = ['USD', 'UGX', 'KES', 'EUR', 'GBP'];

const optionalNumber = (value: unknown) => (value === '' || value == null ? null : Number(value));

export default function AddPropertyPage() {
  const { id } = useParams<{ id?: string }>();
  const navigate = useNavigate();
  const isEdit = Boolean(id);
  const back = useGoBack('/owner/properties');
  const queryClient = useQueryClient();
  const [photos, setPhotos] = React.useState<FormPhoto[]>([]);
  const [point, setPoint] = React.useState<Point | null>(null);
  const [organization, setOrganization] = React.useState('');
  // Kept so that a retry after a failed photo neither lists the property twice nor sends photos again.
  const progress = React.useRef({ requestId: crypto.randomUUID() as string, id, sent: new Map<string, string>() });
  const [amenities, setAmenities] = React.useState<string[]>([]);

  const { data: existing, isLoading, error: loadError, refetch } = useQuery({
    queryKey: ['property', id],
    queryFn: () => propertiesApi.show(id!),
    enabled: isEdit,
    refetchOnWindowFocus: false,
  });

  const { register, handleSubmit, formState: { errors }, reset, watch, setValue } = useForm<FormInput, unknown, FormValues>({
    resolver: zodResolver(schema),
    defaultValues: { currency: 'UGX', category: 'rent', type: 'house', size_unit: 'sqm', metadata: {} },
  });

  React.useEffect(() => {
    if (existing) {
      reset({
        title: existing.title,
        description: existing.description,
        price: existing.category === 'rent' && ['weekly', 'yearly'].includes(String(existing.metadata?.rent_period)) || existing.price == null ? undefined : Number(existing.price),
        currency: existing.currency ?? 'UGX',
        category: (existing.category as 'rent' | 'sale') ?? 'rent',
        type: existing.type ?? 'house',
        address: existing.address,
        city: existing.city,
        state: existing.state,
        country: existing.country,
        house_age: existing.house_age == null ? undefined : Number(existing.house_age),
        available_from: existing.available_from?.slice(0, 10),
        size: existing.size == null ? undefined : Number(existing.size),
        size_unit: (existing.size_unit as FormValues['size_unit']) ?? 'sqm',
        metadata: { ...existing.metadata, ...(existing.category === 'rent' ? { rent_period: 'monthly' } : {}) },
      });
      setAmenities(existing.amenities ?? []);
      setPoint(mapPoint(existing.latitude, existing.longitude));
      setPhotos((existing.gallery ?? []).map((photo) => ({ key: String(photo.id), url: photo.url })));
    }
  }, [existing, reset]);

  const type = watch('type');
  const category = watch('category');
  const metadata = watch('metadata') ?? {};
  const fields = listingFields(type, category, metadata);
  const areaUnit = watch('size_unit') ?? 'sqm';
  const minimumAreaApplies = ugandaLand(watch('country') ?? '', assetType(type, metadata));
  React.useEffect(() => {
    if (type === 'bank_property') setValue('category', 'sale');
    if (type === 'rental') setValue('category', 'rent');
  }, [type, setValue]);

  const { mutate, isPending } = useMutation({
    mutationFn: async (data: FormValues) => {
      const form = new FormData();
      const land = assetType(data.type, data.metadata) === 'land';
      const payload = {
        ...data, metadata: cleanMetadata(data.type, data.category, data.metadata), latitude: point?.lat, longitude: point?.lng,
        available_from: data.category === 'sale' ? null : data.available_from, house_age: land ? null : data.house_age,
        ...(isEdit ? {} : { client_request_id: progress.current.requestId, organization }),
      };
      Object.entries(payload).forEach(([k, v]) => appendFormValue(form, k, v));
      const selectedAmenities = cleanAmenities(assetType(data.type, data.metadata), amenities);
      if (selectedAmenities.length) selectedAmenities.forEach((a) => form.append('amenities[]', a));
      else form.append('amenities', ''); // Clear old selections on update.
      const saved = await propertiesApi.save(progress.current.id, form);
      progress.current.id = saved.id;
      await savePhotos({
        remove: (photo) => propertiesApi.deleteMedia(saved.id, photo),
        upload: (file, key) => propertiesApi.addMedia(saved.id, file, key),
        order: (ids) => propertiesApi.orderMedia(saved.id, ids),
      }, (existing?.gallery ?? []).map((photo) => String(photo.id)), photos, progress.current.sent);
      // Apartments and rentals are let by the room, as in the phone app.
      return { id: saved.id, rooms: !isEdit && !land && (data.type === 'apartment' || data.category === 'rent') };
    },
    onSuccess: ({ id: savedId, rooms }) => {
      toast.success(isEdit ? 'Property updated.' : rooms ? 'Property listed. Add its rooms or units next.' : 'Property listed.');
      navigate(rooms ? `/owner/properties/${savedId}/rooms` : `/properties/${savedId}`, { replace: true });
    },
    onSettled: () => { void queryClient.invalidateQueries({ queryKey: ['property', progress.current.id] }); void queryClient.invalidateQueries({ queryKey: ['owner-properties'] }); },
    onError: (err) => toast.error(`${extractApiError(err)}${progress.current.id && !isEdit ? ' Your property is saved. Try again to finish its photos.' : ''}`),
  });

  function toggleAmenity(a: string) {
    setAmenities((prev) => prev.includes(a) ? prev.filter((x) => x !== a) : [...prev, a]);
  }

  return (
    <div className="page-content page-enter">
      <div className="container narrow">
        <PageHeader back="/owner/properties" title={isEdit ? 'Edit property' : 'List a property'} />
        {isLoading ? <RowsLoading /> : isEdit && !existing ? <ErrorState title="We could not load this property" error={loadError} retry={() => void refetch()} /> :
        <form onSubmit={handleSubmit((d) => mutate(d), () => { toast.error('Some details are missing or wrong. Check the marked fields.'); })} noValidate>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 20 }}>

            {/* Basic Info */}
            <div className="card pad">
              <h2 className="form-title">Basic information</h2>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
                {!isEdit && <OrganizationChoice value={organization} onChange={setOrganization} />}
                <div className="form-group">
                  <label className="form-label" htmlFor="prop-title">Title *</label>
                  <input id="prop-title" className={`form-control${errors.title ? ' error' : ''}`} placeholder="e.g. 3-Bedroom House in Ntinda" {...register('title')} />
                  {errors.title && <span className="form-error">{errors.title.message}</span>}
                </div>

                <div className="form-group">
                  <label className="form-label" htmlFor="prop-desc">Description</label>
                  <textarea id="prop-desc" className="form-control" rows={4} placeholder="Describe the property…" style={{ resize: 'vertical' }} {...register('description')} />
                </div>

                <div className="field-grid">
                  <div className="form-group">
                    <label className="form-label" htmlFor="prop-category">For sale or rent *</label>
                    <select className={`form-control${errors.category ? ' error' : ''}`} id="prop-category" disabled={['bank_property', 'rental'].includes(type)} {...register('category')}>
                      {type !== 'bank_property' && <option value="rent">For rent</option>}
                      {type !== 'rental' && <option value="sale">For sale</option>}
                    </select>
                  </div>
                  <div className="form-group">
                    <label className="form-label" htmlFor="prop-type">Property type *</label>
                    <select className={`form-control${errors.type ? ' error' : ''}`} id="prop-type" {...register('type')}>
                      {PROPERTY_TYPES.map((t) => <option key={t} value={t} style={{ textTransform: 'capitalize' }}>{label(t)}</option>)}
                    </select>
                  </div>
                </div>

                {type === 'bank_property' && <div className="form-group">
                  <label className="form-label" htmlFor="prop-asset-type">Property the bank is selling *</label>
                  <select id="prop-asset-type" className="form-control" {...register('metadata.asset_type')}>
                    <option value="">Select property type…</option>
                    {ASSET_TYPES.map(asset => <option key={asset} value={asset}>{label(asset)}</option>)}
                  </select>
                  {errors.metadata?.asset_type?.message && <span className="form-error">{String(errors.metadata.asset_type.message)}</span>}
                </div>}

                <div className="field-grid">
                  <div className="form-group">
                    <label className="form-label" htmlFor="prop-price">{category === 'rent' ? 'Rent per month' : type === 'bank_property' && metadata.sale_method === 'auction' ? 'Reserve price' : 'Asking price'} *</label>
                    <input id="prop-price" type="number" step="any" className={`form-control${errors.price ? ' error' : ''}`} placeholder="0" {...register('price', { valueAsNumber: true })} />
                    {errors.price && <span className="form-error">{errors.price.message}</span>}
                  </div>
                  <div className="form-group">
                    <label className="form-label" htmlFor="prop-currency">Currency</label>
                    <select className="form-control" id="prop-currency" {...register('currency')}>
                      {CURRENCIES.map((c) => <option key={c} value={c}>{c}</option>)}
                    </select>
                  </div>
                </div>
              </div>
            </div>

            <div className="card pad">
              <h2 className="form-title">{label(type)} details &amp; {category === 'rent' ? 'rental' : 'sale'} terms</h2>
              <p style={{ marginBottom: 16 }}>Fields marked * are required. {type === 'bank_property' ? 'Describe the bank-owned asset and how it will be sold.' : 'Enter details that apply to this property.'}</p>
              <div className="field-grid">
                <div className="form-group">
                  <label className="form-label" htmlFor="prop-size">{assetType(type, metadata) === 'land' ? 'Plot area *' : 'Floor area (optional)'}</label>
                  <input id="prop-size" className="form-control" type="number" step="any" min={minimumAreaApplies ? minimumLandArea(areaUnit) : 0} {...register('size', { setValueAs: optionalNumber })} />
                  {minimumAreaApplies && <p style={{ marginTop: 8, fontSize: '0.85rem', color: 'var(--color-text-muted)' }}>{landAreaGuidance(areaUnit)}</p>}
                  {errors.size && <span className="form-error">{errors.size.message}</span>}
                </div>
                <div className="form-group">
                  <label className="form-label" htmlFor="prop-size-unit">Area unit{assetType(type, metadata) === 'land' || watch('size') != null ? ' *' : ''}</label>
                  <select id="prop-size-unit" className="form-control" {...register('size_unit')}>
                    {['sqm', 'sqft', 'acres', 'hectares'].map(unit => <option key={unit} value={unit}>{unit}</option>)}
                  </select>
                </div>
                {assetType(type, metadata) !== 'land' && <div className="form-group">
                  <label className="form-label" htmlFor="prop-age">Building age in years (optional)</label>
                  <input id="prop-age" className="form-control" type="number" min={0} max={200} step={1} {...register('house_age', { setValueAs: optionalNumber })} />
                  {errors.house_age && <span className="form-error">{errors.house_age.message}</span>}
                </div>}
                {category === 'rent' && <div className="form-group">
                  <label className="form-label" htmlFor="prop-available">Available from (optional)</label>
                  <input id="prop-available" className="form-control" type="date" {...register('available_from')} />
                </div>}
                {fields.filter(field => field.key !== 'asset_type').map(field => {
                  const path = `metadata.${field.key}` as const;
                  const message = errors.metadata?.[field.key]?.message;
                  return <div key={`${type}-${category}-${field.key}`} className="form-group">
                    <label className="form-label" htmlFor={`prop-${field.key}`}>{field.label}{field.required ? ' *' : ' (optional)'}</label>
                    {field.options ? <select id={`prop-${field.key}`} className="form-control" {...register(path)}>
                      <option value="">Select…</option>
                      {field.options.map(option => <option key={option} value={option}>{label(option)}</option>)}
                    </select> : <input id={`prop-${field.key}`} className="form-control" type={field.date ? 'date' : field.number ? 'number' : 'text'} step={field.integer ? '1' : 'any'} {...register(path)} />}
                    {message && <span className="form-error">{String(message)}</span>}
                  </div>;
                })}
              </div>
            </div>

            {/* Location */}
            <div className="card pad">
              <h2 className="form-title">Location</h2>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
                <div className="form-group">
                  <label className="form-label" htmlFor="prop-address">Address</label>
                  <input id="prop-address" className="form-control" placeholder="Street address" {...register('address')} />
                </div>
                <div className="field-grid">
                  <div className="form-group">
                    <label className="form-label" htmlFor="prop-city">City *</label>
                    <input id="prop-city" className="form-control" placeholder="e.g. Kampala" {...register('city')} />
                    {errors.city && <span className="form-error">{errors.city.message}</span>}
                  </div>
                  <div className="form-group">
                    <label className="form-label" htmlFor="prop-state">State / region</label>
                    <input id="prop-state" className="form-control" placeholder="e.g. Central" {...register('state')} />
                  </div>
                </div>
                <div className="form-group">
                  <label className="form-label" htmlFor="prop-country">Country *</label>
                  <input id="prop-country" className="form-control" placeholder="e.g. Uganda" {...register('country')} />
                  {errors.country && <span className="form-error">{errors.country.message}</span>}
                </div>
                <LocationPicker value={point} onChange={setPoint} />
              </div>
            </div>

            {/* Amenities */}
            <div className="card pad">
              <h2 className="form-title">Amenities</h2>
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
                {amenityOptions(assetType(type, metadata)).map((a) => (
                  <button key={a} type="button" className={`chip${amenities.includes(a) ? ' active' : ''}`} aria-pressed={amenities.includes(a)} onClick={() => toggleAmenity(a)}>{a}</button>
                ))}
              </div>
            </div>

            {/* Media */}
            <div className="card pad">
              <h2 className="form-title">Photos</h2>
              <PhotoEditor photos={photos} onChange={setPhotos} />
            </div>

            {/* Submit */}
            <div style={{ display: 'flex', gap: 10, paddingBottom: 32 }}>
              <button type="button" className="btn btn-ghost" onClick={back}>Cancel</button>
              <button type="submit" className="btn btn-primary" style={{ flex: 1 }} disabled={isPending} id="submit-property">
                {isPending ? <><Loader2 size={16} style={{ animation: 'spin 0.7s linear infinite' }} /> Saving…</> : isEdit ? 'Save changes' : 'List property'}
              </button>
            </div>
          </div>
        </form>}
      </div>
    </div>
  );
}
