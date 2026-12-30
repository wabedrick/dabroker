import { useRef, useState } from 'react';
import { useNavigate, useParams } from 'react-router-dom';
import { useInfiniteQuery, useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { ArrowLeft, Rocket, TrendingUp } from 'lucide-react';
import toast from 'react-hot-toast';
import { promotionsApi } from '@/api/promotions';
import { useFeatures } from '@/lib/features';
import { extractApiError } from '@/lib/utils';
import { latestBoostStart, localDateTime, validateBoostStart } from './promotionSchedule';

function date(value: string) {
  const parsed = new Date(value);
  return Number.isNaN(parsed.getTime()) ? '—' : parsed.toLocaleString();
}

export default function PropertyPromotionPage() {
  const { id = '' } = useParams();
  const navigate = useNavigate();
  const queryClient = useQueryClient();
  const [start, setStart] = useState('');
  const [reserved, setReserved] = useState(false);
  const keys = useRef(new Map<string, string>());
  const catalog = useQuery({ queryKey: ['promotion-catalog', id], queryFn: () => promotionsApi.catalog(id), enabled: Boolean(id) });
  const history = useInfiniteQuery({
    queryKey: ['property-promotions', id], initialPageParam: 1,
    queryFn: ({ pageParam }) => promotionsApi.history(id, pageParam),
    getNextPageParam: last => last.current_page < last.last_page ? last.current_page + 1 : undefined,
  });
  const reserve = useMutation({
    mutationFn: async () => {
      const when = start ? new Date(start) : null;
      if (!catalog.data?.included_boost.can_reserve) throw new Error('This property is not currently eligible for an included boost.');
      const error = validateBoostStart(start, catalog.data.included_boost);
      if (error) throw new Error(error);
      const key = when?.toISOString() ?? 'now';
      if (!keys.current.has(key)) keys.current.set(key, crypto.randomUUID());
      await promotionsApi.reserve(id, keys.current.get(key)!, when?.toISOString());
    },
    onSuccess: () => {
      setReserved(true);
      toast.success('Included boost reserved. No payment was charged.');
      queryClient.invalidateQueries({ queryKey: ['promotion-catalog', id] });
      queryClient.invalidateQueries({ queryKey: ['property-promotions', id] });
      queryClient.invalidateQueries({ queryKey: ['properties'] });
      queryClient.invalidateQueries({ queryKey: ['promoted-properties'] });
    },
    onError: error => toast.error(error instanceof Error && !('response' in error) ? error.message : extractApiError(error)),
  });
  const enabled = useFeatures().digital_purchases;
  const data = catalog.data;
  const boost = data?.included_boost;
  const items = history.data?.pages.flatMap(page => page.data) ?? [];

  return <div className="page-content page-enter"><div className="container" style={{ maxWidth: 840, paddingTop: 24, paddingBottom: 40 }}>
    <button className="btn btn-ghost" onClick={() => navigate('/owner/properties')}><ArrowLeft size={18} /> My properties</button>
    <div style={{ padding: '24px 0' }}><TrendingUp size={36} /><h1 style={{ marginTop: 16 }}>Give your property more visibility</h1>
      <p className="text-muted" style={{ marginTop: 12 }}>Search promotions appear first in matching default results, followed by subscribed owners. Category, location and budget filters always apply. Price and distance sorts keep their order.</p></div>
    {catalog.isPending && <div className="spinner spinner-md" />}
    {catalog.isError && <div className="card" style={{ padding: 24 }}><p>{extractApiError(catalog.error)}</p><button className="btn" onClick={() => catalog.refetch()}>Retry</button></div>}
    {data && !enabled && <p className="card" role="status" style={{ padding: 24, marginBottom: 24 }}>Promotions are not available at the moment. Your earlier promotions are listed below.</p>}
    {data && enabled && <>
      <h2 style={{ marginBottom: 16 }}>{data.property.title}</h2>
      <section className="card" style={{ padding: 24, marginBottom: 24 }}>
        <h3>Included search boost</h3>
        {boost?.plan_name && <p className="text-muted">{boost.plan_name}</p>}
        <p style={{ fontSize: '1.3rem', fontWeight: 600, marginTop: 16 }}>{boost?.remaining ?? 0} of {boost?.allowance ?? 0} boosts remaining</p>
        <p className="text-muted">{boost?.duration_days ?? 0} day boost · allowance resets {boost ? date(boost.resets_at) : '—'}</p>
        <p style={{ margin: '16px 0' }}>Included in your plan. No additional payment is taken. A boost does not guarantee enquiries, rentals or a sale.</p>
        {boost?.unavailable_reason && <p role="status" style={{ marginBottom: 16 }}>{boost.unavailable_reason}</p>}
        <label className="form-label" htmlFor="boost-start">Start time (leave empty to start now)</label>
        <input id="boost-start" type="datetime-local" className="form-control" value={start} min={localDateTime(new Date())} max={boost ? localDateTime(latestBoostStart(boost)) : undefined} disabled={reserve.isPending || !boost?.can_reserve}
          onChange={event => { setStart(event.target.value); setReserved(false); }} />
        <button className="btn btn-primary" style={{ marginTop: 20 }} disabled={!boost?.can_reserve || reserve.isPending || reserved} onClick={() => reserve.mutate()}>
          <Rocket size={18} /> {reserve.isPending ? 'Reserving…' : reserved ? 'Boost reserved' : 'Use included boost'}
        </button>
      </section>
      <section className="card" style={{ padding: 24, marginBottom: 24 }}><h3>Promotion packages</h3>
        <p className="text-muted" style={{ margin: '12px 0' }}>Additional promotion purchases will be available when payments are enabled.</p>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(200px, 1fr))', gap: 12 }}>
          {data.offers.map(offer => <div key={offer.code} style={{ padding: 16, background: 'var(--color-surface-2)', borderRadius: 12 }}>
            <strong>{offer.name}</strong><p>{new Intl.NumberFormat('en-UG', { style: 'currency', currency: data.country.currency }).format(offer.price_minor / 10 ** data.country.currency_decimals)}</p>
            <p className="text-muted">{offer.terms.duration_days} days · {offer.terms.placement}</p>
          </div>)}
        </div>
      </section>
    </>}
    <section><h2>Promotion history</h2><p className="text-muted" style={{ margin: '12px 0' }}>Impressions count delivered sponsored results. Views and enquiries count activity, not unique visitors or confirmed conversions.</p>
      {history.isPending && <div className="spinner spinner-md" />}
      {history.isError && <div role="alert"><p>{extractApiError(history.error)}</p><button className="btn" onClick={() => history.refetch()}>Retry history</button></div>}
      {history.isSuccess && !items.length && <p>No promotions yet. Your reserved boosts will appear here.</p>}
      {items.map(item => <article key={item.public_id} className="card" style={{ padding: 20, marginTop: 12 }}>
        <strong>{item.state.replaceAll('_', ' ')}</strong><p>{date(item.starts_at)} — {date(item.ends_at)}</p>
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 20, marginTop: 12 }}><span>Impressions: {Number(item.impressions)}</span><span>Views: {Number(item.views)}</span><span>Enquiries: {Number(item.enquiries)}</span></div>
      </article>)}
      {history.hasNextPage && <button className="btn" style={{ marginTop: 16 }} disabled={history.isFetchingNextPage} onClick={() => history.fetchNextPage()}>{history.isFetchingNextPage ? 'Loading…' : 'Load more promotions'}</button>}
    </section>
  </div></div>;
}
