import { useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import api from '@/lib/axios';
import { extractApiError } from '@/lib/utils';

interface Country {
  code: string;
  name: string;
  currency: string;
  currency_symbol: string;
  currency_decimals: number;
  active: boolean | number;
}

interface EvidenceRule {
  country_code: string;
  kind: 'property' | 'lodging';
  listing_type: string;
  minimum_documents: number;
  accepted_evidence?: string[] | null;
  instructions: string;
}

function EvidenceRuleForm({ country, rules }: { country: string; rules: EvidenceRule[] }) {
  const client = useQueryClient();
  const [kind, setKind] = useState<EvidenceRule['kind']>('property');
  const [listingType, setListingType] = useState('*');
  const existing = rules.find((rule) => rule.kind === kind && rule.listing_type === listingType);
  const save = useMutation({
    mutationFn: (rule: EvidenceRule) => api.put('/admin/marketplace/countries/' + country + '/ownership-requirements', rule),
    onSuccess: () => client.invalidateQueries({ queryKey: ['marketplace-admin-catalog'] }),
  });
  return <details className="card" style={{ padding: 16, marginBottom: 12 }}>
    <summary>Ownership evidence requirements · {country}</summary>
    <label>Listing category <select value={kind} onChange={(e) => { setKind(e.target.value as EvidenceRule['kind']); save.reset(); }}>
      <option value="property">Real estate</option><option value="lodging">Accommodation</option>
    </select></label>
    <label>Listing type (use * for all types) <input value={listingType}
      list={'evidence-types-' + country} maxLength={50} onChange={(e) => { setListingType(e.target.value.toLowerCase()); save.reset(); }} /></label>
    <datalist id={'evidence-types-' + country}>
      {rules.filter((rule) => rule.kind === kind).map((rule) => <option key={rule.listing_type} value={rule.listing_type} />)}
    </datalist>
    <form key={kind + '/' + listingType} onSubmit={(event) => {
      event.preventDefault();
      const fields = new FormData(event.currentTarget);
      save.mutate({ country_code: country, kind, listing_type: listingType.trim(),
        minimum_documents: Number(fields.get('minimum')), instructions: String(fields.get('instructions')).trim(),
        accepted_evidence: String(fields.get('accepted')).split('\n').map((value) => value.trim()).filter(Boolean) });
    }}>
      <label>Minimum documents <input name="minimum" type="number" min={1} max={4} required defaultValue={existing?.minimum_documents ?? 1} /></label>
      <label>Accepted evidence and alternatives <textarea name="instructions" required maxLength={1500} defaultValue={existing?.instructions ?? ''} /></label>
      <label>Evidence options, one per line <textarea name="accepted" defaultValue={existing?.accepted_evidence?.join('\n') ?? ''} /></label>
      <button className="btn btn-primary" disabled={save.isPending || !listingType.trim()}>Save requirements</button>
      {save.isSuccess && <p role="status">Requirements saved.</p>}
      {save.error && <p role="alert">{extractApiError(save.error)}</p>}
    </form>
  </details>;
}

interface Offer {
  country_code: string;
  code: string;
  kind: string;
  name: string;
  description?: string;
  price_minor: number;
  annual_price_minor?: number | null;
  terms: Record<string, number | string | string[]>;
  active: boolean;
}

function OfferEditor({ initial }: { initial: Offer }) {
  const [offer, setOffer] = useState(initial);
  const client = useQueryClient();
  const save = useMutation({
    mutationFn: () => api.put('/admin/marketplace/countries/' + offer.country_code + '/offers/' + offer.code, offer),
    onSuccess: () => client.invalidateQueries({ queryKey: ['marketplace-admin-catalog'] }),
  });
  const fields = offer.kind === 'owner_plan'
    ? ['active_listings', 'monthly_boosts', 'staff_accounts', 'trial_days', 'grace_days', 'discount_basis_points']
    : offer.kind === 'booking_commission' ? ['rate_basis_points']
      : offer.kind === 'property_promotion' ? ['duration_days'] : [];

  return <details className="card" style={{ padding: 16, marginBottom: 12 }}>
    <summary>{offer.name} ({offer.country_code})</summary>
    <form onSubmit={(event) => { event.preventDefault(); save.mutate(); }}>
      <label>Name <input value={offer.name} required onChange={(event) => setOffer({ ...offer, name: event.target.value })} /></label>
      <label>Description <textarea value={offer.description ?? ''} onChange={(event) => setOffer({ ...offer, description: event.target.value })} /></label>
      <label>Price in minor units <input type="number" min={0} value={offer.price_minor}
        onChange={(event) => setOffer({ ...offer, price_minor: Number(event.target.value) })} /></label>
      {offer.kind.endsWith('_plan') && <label>Annual price in minor units <input type="number" min={0}
        value={offer.annual_price_minor ?? ''} onChange={(event) => setOffer({
          ...offer, annual_price_minor: event.target.value === '' ? null : Number(event.target.value),
        })} /></label>}
      {fields.map((field) => <label key={field}>{field.replaceAll('_', ' ')} <input type="number" min={0}
        value={Number(offer.terms[field] ?? 0)} onChange={(event) => setOffer({
          ...offer, terms: { ...offer.terms, [field]: Number(event.target.value) },
        })} /></label>)}
      {offer.kind === 'property_promotion' && <label>Placement <select value={String(offer.terms.placement)}
        onChange={(event) => setOffer({ ...offer, terms: { ...offer.terms, placement: event.target.value } })}>
        <option value="search">Search</option><option value="featured">Featured</option><option value="homepage">Homepage</option>
      </select></label>}
      {offer.kind === 'owner_plan' && <>
        <p>Discount: 100 basis points = 1%. Dates must include a timezone, for example 2026-12-01T00:00:00Z. Leave both blank to disable.</p>
        {['discount_starts_at', 'discount_ends_at'].map(field => <label key={field}>{field.replaceAll('_', ' ')}
          <input value={String(offer.terms[field] ?? '')} onChange={event => setOffer({ ...offer,
            terms: { ...offer.terms, [field]: event.target.value } })} /></label>)}
      </>}
      <label><input type="checkbox" checked={offer.active}
        onChange={(event) => setOffer({ ...offer, active: event.target.checked })} /> Active</label>
      <button type="submit" className="btn btn-primary" disabled={save.isPending}>Save offer</button>
      {save.isSuccess && <p role="status">Offer saved.</p>}
      {save.error && <p role="alert">{extractApiError(save.error)}</p>}
    </form>
  </details>;
}

export default function AdminMarketplaceCatalog() {
  const client = useQueryClient();
  const catalog = useQuery({
    queryKey: ['marketplace-admin-catalog'],
    queryFn: async () => (await api.get<{ countries: Country[]; offers: Offer[]; evidence_requirements: EvidenceRule[] }>('/admin/marketplace/catalog')).data,
  });
  const toggle = useMutation({
    mutationFn: (country: Country) => api.put('/admin/marketplace/countries/' + country.code, {
      ...country, active: !country.active,
    }),
    onSuccess: () => client.invalidateQueries({ queryKey: ['marketplace-admin-catalog'] }),
  });

  return <main className="page-content container">
    <h1>Marketplace catalog</h1>
    {catalog.isPending && <p>Loading catalog...</p>}
    {catalog.isError && <button onClick={() => void catalog.refetch()}>Could not load catalog. Retry</button>}
    {catalog.data?.countries.length === 0 && <p>No markets configured.</p>}
    {catalog.data?.countries.map((country) => <p key={country.code}>
      {country.name} ({country.currency}) <button className="btn btn-ghost" disabled={toggle.isPending}
        onClick={() => toggle.mutate(country)}>{country.active ? 'Deactivate' : 'Activate'}</button>
    </p>)}
    {toggle.error && <p role="alert">{extractApiError(toggle.error)}</p>}
    {catalog.data?.countries.map((country) => <EvidenceRuleForm key={country.code} country={country.code}
      rules={(catalog.data.evidence_requirements ?? []).filter((rule) => rule.country_code === country.code)} />)}
    {catalog.data?.offers.map((offer) => <OfferEditor key={offer.country_code + '/' + offer.code} initial={offer} />)}
  </main>;
}
