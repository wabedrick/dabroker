import React from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import { useForm } from 'react-hook-form';
import { zodResolver } from '@hookform/resolvers/zod';
import { z } from 'zod';
import { useMutation, useQuery } from '@tanstack/react-query';
import { ArrowLeft, Loader2, Upload, X } from 'lucide-react';
import { propertiesApi } from '@/api/properties';
import { extractApiError } from '@/lib/utils';
import toast from 'react-hot-toast';

const schema = z.object({
  title: z.string().min(5, 'Title must be at least 5 characters'),
  description: z.string().optional(),
  price: z.number({ invalid_type_error: 'Price required' }).positive(),
  currency: z.string().default('USD'),
  category: z.enum(['rent', 'sale']),
  type: z.string().min(1, 'Type is required'),
  address: z.string().optional(),
  city: z.string().optional(),
  state: z.string().optional(),
  country: z.string().optional(),
  size: z.number().optional(),
  size_unit: z.string().optional(),
});

type FormData = z.infer<typeof schema>;

const PROPERTY_TYPES = ['house', 'apartment', 'land', 'office', 'commercial', 'studio', 'warehouse'];
const AMENITY_OPTIONS = ['24/7 Security', 'Serviced', 'Generator Backup', 'Elevator Available', 'Self-Contained', 'Separate Yaka Meter', 'Gated Compound', 'Parking', 'Swimming Pool'];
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

  const { register, handleSubmit, formState: { errors }, reset } = useForm<FormData>({
    resolver: zodResolver(schema),
    defaultValues: { currency: 'USD', category: 'rent', type: 'house' },
  });

  React.useEffect(() => {
    if (existing) {
      reset({
        title: existing.title,
        description: existing.description,
        price: existing.price ?? undefined,
        currency: existing.currency ?? 'USD',
        category: (existing.category as 'rent' | 'sale') ?? 'rent',
        type: existing.type ?? 'house',
        address: existing.address,
        city: existing.city,
        state: existing.state,
        country: existing.country,
        size: existing.size ?? undefined,
        size_unit: existing.size_unit,
      });
      setAmenities(existing.amenities ?? []);
    }
  }, [existing, reset]);

  const { mutate, isPending } = useMutation({
    mutationFn: (data: FormData) => {
      const form = new FormData();
      Object.entries(data).forEach(([k, v]) => { if (v != null) form.append(k, String(v)); });
      amenities.forEach((a) => form.append('amenities[]', a));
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
                    <select className={`form-control${errors.category ? ' error' : ''}`} id="prop-category" {...register('category')}>
                      <option value="rent">For Rent</option>
                      <option value="sale">For Sale</option>
                    </select>
                  </div>
                  <div className="form-group">
                    <label className="form-label">Property Type *</label>
                    <select className={`form-control${errors.type ? ' error' : ''}`} id="prop-type" {...register('type')}>
                      {PROPERTY_TYPES.map((t) => <option key={t} value={t} style={{ textTransform: 'capitalize' }}>{t.charAt(0).toUpperCase() + t.slice(1)}</option>)}
                    </select>
                  </div>
                </div>

                <div style={{ display: 'grid', gridTemplateColumns: '1fr 120px', gap: 14 }}>
                  <div className="form-group">
                    <label className="form-label" htmlFor="prop-price">Price *</label>
                    <input id="prop-price" type="number" className={`form-control${errors.price ? ' error' : ''}`} placeholder="0" {...register('price', { valueAsNumber: true })} />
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
                    <label className="form-label">City</label>
                    <input className="form-control" placeholder="e.g. Kampala" {...register('city')} />
                  </div>
                  <div className="form-group">
                    <label className="form-label">State / Region</label>
                    <input className="form-control" placeholder="e.g. Central" {...register('state')} />
                  </div>
                </div>
                <div className="form-group">
                  <label className="form-label">Country</label>
                  <input className="form-control" placeholder="e.g. Uganda" {...register('country')} />
                </div>
              </div>
            </div>

            {/* Amenities */}
            <div className="card" style={{ padding: 24 }}>
              <h3 style={{ marginBottom: 16, fontSize: '1rem' }}>Amenities</h3>
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
                {AMENITY_OPTIONS.map((a) => (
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
