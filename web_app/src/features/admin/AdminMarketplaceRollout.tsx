import { useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import api from '@/lib/axios';
import { extractApiError } from '@/lib/utils';

interface Flag {
  scope: string;
  feature: string;
  enabled: boolean;
}

interface Allowance {
  public_id: string;
  country_code: string;
  user_id: number | null;
  organization_id: number | null;
  listing_limit: number;
  starts_at: string;
  ends_at: string;
  revoked_at: string | null;
}

const base = '/admin/marketplace';

function FeatureFlags() {
  const client = useQueryClient();
  const [scope, setScope] = useState('global');
  const flags = useQuery({
    queryKey: ['marketplace-rollout-flags'],
    queryFn: async () => (await api.get<{
      flags: Flag[];
      defaults: Record<string, boolean>;
      markets: { code: string; name: string }[];
    }>(base + '/feature-flags')).data,
  });
  const save = useMutation({
    mutationFn: ({ feature, enabled }: { feature: string; enabled: boolean | null }) =>
      api.put(base + '/feature-flags/' + scope + '/' + feature, { enabled }),
    onSuccess: () => client.invalidateQueries({ queryKey: ['marketplace-rollout-flags'] }),
  });

  return <section className="card" style={{ padding: 20 }}>
    <h2>Feature flags</h2>
    <p>Flags configure rollout. Live checkout requires a separate integration and approval.</p>
    {flags.isPending && <p>Loading flags...</p>}
    {flags.error && <p role="alert">{extractApiError(flags.error)}</p>}
    {flags.data && <>
      <label className="form-group">Market
        <select className="form-control" value={scope} disabled={save.isPending} onChange={(event) => setScope(event.target.value)}>
          <option value="global">Global settings</option>
          {flags.data.markets.map((market) => <option value={market.code} key={market.code}>{market.name}</option>)}
        </select>
      </label>
      {Object.entries(flags.data.defaults).map(([feature, defaultEnabled]) => {
        const current = flags.data.flags.find((flag) => flag.scope === scope && flag.feature === feature);
        const global = flags.data.flags.find((flag) => flag.scope === 'global' && flag.feature === feature);
        const inherited = (scope === 'global' ? undefined : global?.enabled) ?? defaultEnabled;
        return <label key={feature} className="form-group">
          {feature.replaceAll('_', ' ')}
          <select className="form-control" disabled={save.isPending} value={String(current?.enabled ?? 'inherit')}
            onChange={(event) => save.mutate({
              feature, enabled: event.target.value === 'inherit' ? null : event.target.value === 'true',
            })}>
            <option value="inherit">Inherit ({inherited ? 'on' : 'off'})</option>
            <option value="true">On</option>
            <option value="false">Off</option>
          </select>
        </label>;
      })}
    </>}
    {save.error && <p role="alert">{extractApiError(save.error)}</p>}
  </section>;
}

function ListingAllowances() {
  const client = useQueryClient();
  const [scope, setScope] = useState('user_id');
  const [page, setPage] = useState(1);
  const allowances = useQuery({
    queryKey: ['marketplace-listing-allowances', page],
    queryFn: async () => (await api.get<{ data: Allowance[]; last_page: number }>(
      base + '/listing-allowances', { params: { page } },
    )).data,
  });
  const invalidate = () => client.invalidateQueries({ queryKey: ['marketplace-listing-allowances'] });
  const grant = useMutation({
    mutationFn: (data: Record<string, string | number>) => api.post(base + '/listing-allowances', data),
    onSuccess: () => { setPage(1); return invalidate(); },
  });
  const revoke = useMutation({
    mutationFn: (id: string) => api.delete(base + '/listing-allowances/' + id),
    onSuccess: invalidate,
  });

  return <section className="card" style={{ padding: 20 }}>
    <h2>Temporary listing allowances</h2>
    {allowances.isPending && <p>Loading allowances...</p>}
    {allowances.error && <p role="alert">{extractApiError(allowances.error)}</p>}
    {allowances.data && <>
      <form onSubmit={(event) => {
        event.preventDefault();
        const form = new FormData(event.currentTarget);
        grant.mutate({
          country_code: String(form.get('market')).toUpperCase(),
          [scope]: Number(form.get('subject')),
          listing_limit: Number(form.get('limit')),
          starts_at: new Date(String(form.get('starts'))).toISOString(),
          ends_at: new Date(String(form.get('ends'))).toISOString(),
        });
      }}>
        <label className="form-group">Country code <input className="form-control" name="market" required maxLength={2} pattern="[A-Za-z]{2}" placeholder="UG" /></label>
        <label className="form-group">Grant to <select className="form-control" value={scope} onChange={(event) => setScope(event.target.value)}>
          <option value="user_id">Owner account</option>
          <option value="organization_id">Organization</option>
        </select></label>
        <label className="form-group">{scope === 'user_id' ? 'Owner account ID' : 'Organization ID'} <input className="form-control" name="subject" type="number" min={1} required /></label>
        <label className="form-group">Total listing limit <input className="form-control" name="limit" type="number" min={1} required /></label>
        <label className="form-group">Starts (local time) <input className="form-control" name="starts" type="datetime-local" required /></label>
        <label className="form-group">Ends (local time) <input className="form-control" name="ends" type="datetime-local" required /></label>
        <button type="submit" className="btn btn-primary" disabled={grant.isPending}>Grant allowance</button>
      </form>
      {grant.isSuccess && <p role="status">Allowance granted.</p>}
      {grant.error && <p role="alert">{extractApiError(grant.error)}</p>}
      {revoke.error && <p role="alert">{extractApiError(revoke.error)}</p>}
      {allowances.data.data.length === 0 && <p>No temporary allowances.</p>}
      <ul>{allowances.data.data.map((item) => <li key={item.public_id}>
        {item.country_code} · {item.user_id ? 'Account ' + item.user_id : 'Organization ' + item.organization_id}
        {' · ' + item.listing_limit + ' listings · ends ' + new Date(item.ends_at).toLocaleString()}
        {item.revoked_at ? ' · revoked' : new Date(item.ends_at).getTime() <= Date.now() ? ' · expired' : <>
          {' '}<button type="button" className="btn btn-ghost" disabled={revoke.isPending}
            onClick={() => revoke.mutate(item.public_id)}>Revoke</button>
        </>}
      </li>)}</ul>
      {allowances.data.last_page > 1 && <>
        <button type="button" disabled={page <= 1} onClick={() => setPage(page - 1)}>Previous</button>
        <button type="button" disabled={page >= allowances.data.last_page} onClick={() => setPage(page + 1)}>Next</button>
      </>}
    </>}
  </section>;
}

export default function AdminMarketplaceRollout() {
  return <main className="page-content container">
    <h1>Marketplace rollout</h1>
    <FeatureFlags />
    <ListingAllowances />
  </main>;
}
