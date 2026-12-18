import { amenityOptions, cleanAmenities } from './propertyAmenities';
import { ugandaLand, minimumLandArea, landAreaGuidance } from './landPlotArea';
import React from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import { useForm } from 'react-hook-form';
import { zodResolver } from '@hookform/resolvers/zod';
import { z } from 'zod';
import { listingSchema as schema, PROPERTY_TYPES, ASSET_TYPES, listingFields, cleanMetadata, assetType, label, appendFormValue } from './propertyListingForm';
import { useMutation, useQuery } from '@tanstack/react-query';
import { ArrowLeft, Loader2, Upload, X } from 'lucide-react';
import { propertiesApi } from '@/api/properties';
import { extractApiError } from '@/lib/utils';
import toast from 'react-hot-toast';

type FormValues = z.output<typeof schema>;
type FormInput = z.input<typeof schema>;

const CURRENCIES = ['USD', 'UGX', 'KES', 'EUR', 'GBP'];

export default function AddPropertyPage() {
  const { id } = useParams<{ id?: string }>();
  const navigate = useNavigate();
  const isEdit = Boolean(id);
  const [files, setFiles] = React.useState<File[]>([]);
  const [amenities, setAmenities] = React.useState<string[]>([]);
  const fileInputRef = React.useRef<HTMLInputElement>(null);

  const { data: existing } = useQuery({
    queryKey: ['property', id],
    queryFn: () => propertiesApi.show(id!).then((r) => r.data),
    enabled: isEdit,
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
        price: existing.category === 'rent' && ['weekly', 'yearly'].includes(String(existing.metadata?.rent_period)) ? undefined : existing.price ?? undefined,
        currency: existing.currency ?? 'UGX',
        category: (existing.category as 'rent' | 'sale') ?? 'rent',
        type: existing.type ?? 'house',
        address: existing.address,
        city: existing.city,
        state: existing.state,
        country: existing.country,
        size: existing.size == null ? undefined : Number(existing.size),
        size_unit: (existing.size_unit as FormValues['size_unit']) ?? 'sqm',
        metadata: { ...existing.metadata, ...(existing.category === 'rent' ? { rent_period: 'monthly' } : {}) },
      });
      setAmenities(existing.amenities ?? []);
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
    mutationFn: (data: FormValues) => {
      const form = new FormData();
      const payload = { ...data, metadata: cleanMetadata(data.type, data.category, data.metadata), ...(data.category === 'sale' ? { available_from: null } : {}), ...(assetType(data.type, data.metadata) === 'land' ? { house_age: null } : {}) };
      Object.entries(payload).forEach(([k, v]) => appendFormValue(form, k, v));
      const selectedAmenities = cleanAmenities(assetType(data.type, data.metadata), amenities);
      if (selectedAmenities.length) selectedAmenities.forEach((a) => form.append('amenities[]', a));
      else form.append('amenities', ''); // Clear old selections on update.
      files.forEach((f) => form.append('gallery[]', f));
      return isEdit
        ? propertiesApi.update(id!, form).then((r) => r.data)
        : propertiesApi.create(form).then((r) => r.data);
    },
    onSuccess: (p) => {
      toast.success(isEdit ? 'Property updated!' : 'Property listed!');
      navigate(`/properties/${p.id}`);
    },
    onError: (err) => toast.error(extractApiError(err)),
  });

  function handleFiles(incoming: FileList | null) {
    if (!incoming) return;
    setFiles((prev) => [...prev, ...Array.from(incoming)]);
  }

  function toggleAmenity(a: string) {
    setAmenities((prev) => prev.includes(a) ? prev.filter((x) => x !== a) : [...prev, a]);
  }

  return (
    <div className="page-content page-enter">
      <div className="container" style={{ maxWidth: 720 }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '24px 0 20px' }}>
          <button className="icon-btn" onClick={() => navigate(-1)}><ArrowLeft size={18} /></button>
          <h1 style={{ fontSize: '1.5rem' }}>{isEdit ? 'Edit Property' : 'List a Property'}</h1>
        </div>

        <form onSubmit={handleSubmit((d) => mutate(d))} noValidate>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 20 }}>

            {/* Basic Info */}
            <div className="card" style={{ padding: 24 }}>
              <h3 style={{ marginBottom: 18, fontSize: '1rem' }}>Basic Information</h3>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
                <div className="form-group">
                  <label className="form-label" htmlFor="prop-title">Title *</label>
                  <input id="prop-title" className={`form-control${errors.title ? ' error' : ''}`} placeholder="e.g. 3-Bedroom House in Ntinda" {...register('title')} />
                  {errors.title && <span className="form-error">{errors.title.message}</span>}
                </div>

                <div className="form-group">
                  <label className="form-label" htmlFor="prop-desc">Description</label>
                  <textarea id="prop-desc" className="form-control" rows={4} placeholder="Describe the property…" style={{ resize: 'vertical' }} {...register('description')} />
                </div>

                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 14 }}>
                  <div className="form-group">
                    <label className="form-label">Listing Type *</label>
                    <select className={`form-control${errors.category ? ' error' : ''}`} id="prop-category" disabled={['bank_property', 'rental'].includes(type)} {...register('category')}>
                      {type !== 'bank_property' && <option value="rent">For Rent</option>}
                      {type !== 'rental' && <option value="sale">For Sale</option>}
                    </select>
                  </div>
                  <div className="form-group">
                    <label className="form-label">Property Type *</label>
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

                <div style={{ display: 'grid', gridTemplateColumns: '1fr 120px', gap: 14 }}>
                  <div className="form-group">
                    <label className="form-label" htmlFor="prop-price">{category === 'rent' ? 'Rent per month' : type === 'bank_property' && metadata.sale_method === 'auction' ? 'Reserve price' : 'Asking price'} *</label>
                    <input id="prop-price" type="number" step="any" className={`form-control${errors.price ? ' error' : ''}`} placeholder="0" {...register('price', { valueAsNumber: true })} />
                    {errors.price && <span className="form-error">{errors.price.message}</span>}
                  </div>
                  <div className="form-group">
                    <label className="form-label">Currency</label>
                    <select className="form-control" id="prop-currency" {...register('currency')}>
                      {CURRENCIES.map((c) => <option key={c} value={c}>{c}</option>)}
                    </select>
                  </div>
                </div>
              </div>
            </div>

            <div className="card" style={{ padding: 24 }}>
              <h3 style={{ marginBottom: 18, fontSize: '1rem' }}>{label(type)} details &amp; {category === 'rent' ? 'rental' : 'sale'} terms</h3>
              <p style={{ marginBottom: 16 }}>Fields marked * are required. {type === 'bank_property' ? 'Describe the bank-owned asset and how it will be sold.' : 'Enter details that apply to this property.'}</p>
              <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(220px, 1fr))', gap: 16 }}>
                <div className="form-group">
                  <label className="form-label" htmlFor="prop-size">{assetType(type, metadata) === 'land' ? 'Plot area *' : 'Floor area (optional)'}</label>
                  <input id="prop-size" className="form-control" type="number" step="any" min={minimumAreaApplies ? minimumLandArea(areaUnit) : 0} {...register('size', { setValueAs: value => value === '' ? null : Number(value) })} />
                  {minimumAreaApplies && <p style={{ marginTop: 8, fontSize: '0.85rem', color: 'var(--color-text-muted)' }}>{landAreaGuidance(areaUnit)}</p>}
                  {errors.size && <span className="form-error">{errors.size.message}</span>}
                </div>
                <div className="form-group">
                  <label className="form-label" htmlFor="prop-size-unit">Area unit{assetType(type, metadata) === 'land' || watch('size') != null ? ' *' : ''}</label>
                  <select id="prop-size-unit" className="form-control" {...register('size_unit')}>
                    {['sqm', 'sqft', 'acres', 'hectares'].map(unit => <option key={unit} value={unit}>{unit}</option>)}
                  </select>
                </div>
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
            <div className="card" style={{ padding: 24 }}>
              <h3 style={{ marginBottom: 18, fontSize: '1rem' }}>Location</h3>
              <div style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
                <div className="form-group">
                  <label className="form-label">Address</label>
                  <input className="form-control" placeholder="Street address" {...register('address')} />
                </div>
                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 14 }}>
                  <div className="form-group">
                    <label className="form-label">City *</label>
                    <input className="form-control" placeholder="e.g. Kampala" {...register('city')} />
                    {errors.city && <span className="form-error">{errors.city.message}</span>}
                  </div>
                  <div className="form-group">
                    <label className="form-label">State / Region</label>
                    <input className="form-control" placeholder="e.g. Central" {...register('state')} />
                  </div>
                </div>
                <div className="form-group">
                  <label className="form-label">Country *</label>
                  <input className="form-control" placeholder="e.g. Uganda" {...register('country')} />
                  {errors.country && <span className="form-error">{errors.country.message}</span>}
                </div>
              </div>
            </div>

            {/* Amenities */}
            <div className="card" style={{ padding: 24 }}>
              <h3 style={{ marginBottom: 16, fontSize: '1rem' }}>Amenities</h3>
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
                {amenityOptions(assetType(type, metadata)).map((a) => (
                  <button key={a} type="button" className={`chip${amenities.includes(a) ? ' active' : ''}`} onClick={() => toggleAmenity(a)}>{a}</button>
                ))}
              </div>
            </div>

            {/* Media */}
            <div className="card" style={{ padding: 24 }}>
              <h3 style={{ marginBottom: 16, fontSize: '1rem' }}>Photos</h3>
              <div
                style={{ border: '2px dashed var(--color-border)', borderRadius: 12, padding: 32, textAlign: 'center', cursor: 'pointer', transition: 'border-color 0.2s' }}
                onClick={() => fileInputRef.current?.click()}
                onDragOver={(e) => e.preventDefault()}
                onDrop={(e) => { e.preventDefault(); handleFiles(e.dataTransfer.files); }}
              >
                <Upload size={32} style={{ color: 'var(--color-text-faint)', margin: '0 auto 12px' }} />
                <p style={{ fontWeight: 500, marginBottom: 4 }}>Drop photos here or click to upload</p>
                <p style={{ fontSize: '0.82rem', color: 'var(--color-text-faint)' }}>JPG, PNG, WebP up to 10MB each</p>
                <input ref={fileInputRef} type="file" accept="image/*" multiple style={{ display: 'none' }} onChange={(e) => handleFiles(e.target.files)} id="photo-upload" />
              </div>
              {files.length > 0 && (
                <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(100px, 1fr))', gap: 10, marginTop: 14 }}>
                  {files.map((f, i) => (
                    <div key={i} style={{ position: 'relative', aspectRatio: '1', borderRadius: 8, overflow: 'hidden', background: 'var(--color-surface-2)' }}>
                      <img src={URL.createObjectURL(f)} alt={f.name} style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
                      <button type="button" style={{ position: 'absolute', top: 4, right: 4, width: 22, height: 22, borderRadius: '50%', background: 'rgba(0,0,0,0.6)', border: 'none', color: '#fff', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center' }} onClick={() => setFiles((prev) => prev.filter((_, j) => j !== i))}>
                        <X size={12} />
                      </button>
                    </div>
                  ))}
                </div>
              )}
            </div>

            {/* Submit */}
            <div style={{ display: 'flex', gap: 10, paddingBottom: 32 }}>
              <button type="button" className="btn btn-ghost" onClick={() => navigate(-1)}>Cancel</button>
              <button type="submit" className="btn btn-primary" style={{ flex: 1 }} disabled={isPending} id="submit-property">
                {isPending ? <><Loader2 size={16} style={{ animation: 'spin 0.7s linear infinite' }} /> {isEdit ? 'Updating…' : 'Listing…'}</> : isEdit ? 'Update Property' : 'List Property'}
              </button>
            </div>
          </div>
        </form>
      </div>
    </div>
  );
}
