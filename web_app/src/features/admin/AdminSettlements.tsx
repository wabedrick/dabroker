import React from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import api from '@/lib/axios';
import { formatMinor } from '@/lib/minorMoney';
import { extractApiError } from '@/lib/utils';

interface Settlement {
  public_id: string; currency: string; currency_decimals: number; test: boolean; transaction: string | null; new_host: boolean;
  paid_minor: number; refund_minor: number; withheld_fee_minor: number; payout_minor: number; commission_minor: number;
  refund_status: 'none' | 'due' | 'sent'; refund_reference: string | null;
  payout_status: 'none' | 'pending' | 'held' | 'sent'; payout_reference: string | null; payout_due_at: string; payout_due: boolean;
  problem: string | null; resolution: string | null;
  booking: { public_id: string; status: string; cancelled_by: string | null; check_in: string; check_out: string; arrived_at: string | null; lodging: string; guest: string | null; host: string | null };
  account: { method: string; provider: string; name: string; number: string; changed_at: string } | null;
}
type View = 'open' | 'upcoming' | 'done';
const VIEWS: Record<View, string> = { open: 'Needs action', upcoming: 'Waiting for check-in', done: 'Finished' };
const when = (value: string) => new Date(value).toLocaleString();

/** Sends a decision, then reloads the list so nobody acts on old amounts. */
function useDecision(item: Settlement, action: 'payout' | 'refund' | 'resolve') {
  const client = useQueryClient();
  return useMutation({
    mutationFn: (body: object) => api.post(`/admin/marketplace/settlements/${item.public_id}/${action}`, body),
    onSettled: () => client.invalidateQueries({ queryKey: ['admin-settlements'] }),
  });
}

function RecordSent({ item, action }: { item: Settlement; action: 'payout' | 'refund' }) {
  const [reference, setReference] = React.useState('');
  const mutation = useDecision(item, action);
  const minor = action === 'payout' ? item.payout_minor : item.refund_minor;
  const amount = formatMinor(minor, item.currency, item.currency_decimals);
  const person = action === 'payout' ? 'host' : 'guest';
  return <form style={{ marginTop: 12 }} onSubmit={e => {
    e.preventDefault();
    if (confirm(`Have you already sent ${amount} to the ${person} in Flutterwave? This only records it, and tells the ${person} it was sent.`)) {
      mutation.mutate({ amount_minor: minor, reference: reference.trim() });
    }
  }}>
    <label>Flutterwave reference for the {amount} {action}{' '}
      <input required maxLength={120} value={reference} onChange={e => setReference(e.target.value)} disabled={mutation.isPending} />
    </label>{' '}
    <button className="btn btn-primary btn-sm" disabled={mutation.isPending || !reference.trim()}>Record {action} as sent</button>
    {mutation.isError && <p role="alert">{extractApiError(mutation.error)}</p>}
  </form>;
}

function Decide({ item }: { item: Settlement }) {
  const [percent, setPercent] = React.useState('');
  const [note, setNote] = React.useState('');
  const mutation = useDecision(item, 'resolve');
  return <form style={{ marginTop: 12 }} onSubmit={e => {
    e.preventDefault();
    if (confirm(`Refund ${percent}% to the guest? This decision cannot be changed.`)) mutation.mutate({ refund_percent: Number(percent), note: note.trim() });
  }}>
    <label>Refund to the guest (%){' '}
      <input type="number" required min={0} max={100} step={1} value={percent} onChange={e => setPercent(e.target.value)} disabled={mutation.isPending} />
    </label>{' '}
    <label>Explanation, shown to the guest and the host{' '}
      <input required maxLength={500} value={note} onChange={e => setNote(e.target.value)} disabled={mutation.isPending} />
    </label>{' '}
    <button className="btn btn-primary btn-sm" disabled={mutation.isPending || !note.trim()}>Decide</button>
    {mutation.isError && <p role="alert">{extractApiError(mutation.error)}</p>}
  </form>;
}

function Card({ item }: { item: Settlement }) {
  const money = (minor: number) => formatMinor(minor, item.currency, item.currency_decimals);
  const { booking, account } = item;
  return <article className="card" style={{ padding: 16, marginBottom: 12 }}>
    <h2 style={{ fontSize: '1.1rem' }}>{booking.lodging} · {booking.check_in} to {booking.check_out}</h2>
    {item.test && <p><strong>Test payment. Do not send real money.</strong></p>}
    <p>Guest: {booking.guest ?? 'Unknown'} · Host: {booking.host ?? 'Unknown'}{item.new_host && <strong> · New host, check carefully</strong>}</p>
    <p>Booking {booking.public_id} · {booking.status}{booking.cancelled_by && ` by ${booking.cancelled_by}`}{booking.arrived_at && ` · guest arrived ${when(booking.arrived_at)}`}</p>
    <p>Paid {money(item.paid_minor)} · Refund {money(item.refund_minor)} · Host {money(item.payout_minor)} · Commission {money(item.commission_minor)} · Fee kept from refund {money(item.withheld_fee_minor)}</p>
    {item.problem && <p style={{ whiteSpace: 'pre-wrap' }}><strong>Guest’s problem:</strong> {item.problem}</p>}
    {item.resolution && <p><strong>Decision:</strong> {item.resolution}</p>}
    {item.payout_status === 'held' && <Decide item={item} />}
    {item.refund_status === 'due' && <>
      <p>Refund Flutterwave transaction <strong>{item.transaction}</strong>.</p>
      <RecordSent item={item} action="refund" />
    </>}
    {item.refund_status === 'sent' && <p>Refund sent: {item.refund_reference}</p>}
    {item.payout_status === 'pending' && !item.payout_due && <p>Host payout due {when(item.payout_due_at)}</p>}
    {item.payout_due && (account ? <>
      <p>Pay the host by {account.method === 'bank' ? 'bank' : 'mobile money'}: {account.provider}, <strong>{account.number}</strong>, {account.name}. Details last changed {when(account.changed_at)}.</p>
      <RecordSent item={item} action="payout" />
    </> : <p>The host payout is due, but the host has not added payout details.</p>)}
    {item.payout_status === 'sent' && <p>Host paid: {item.payout_reference}</p>}
  </article>;
}

export default function AdminSettlements() {
  const [view, setView] = React.useState<View>('open');
  const [page, setPage] = React.useState(1);
  const query = useQuery({
    queryKey: ['admin-settlements', view, page],
    queryFn: () => api.get<{ data: Settlement[]; last_page: number }>('/admin/marketplace/settlements', { params: { view, page } }).then(r => r.data),
  });
  return <div className="container" style={{ padding: 24 }}>
    <h1>Host payouts and refunds</h1>
    <p>Send the money in Flutterwave first, then record its reference here. This page never moves money.</p>
    <div className="tabs" style={{ marginBottom: 16 }}>
      {(Object.keys(VIEWS) as View[]).map(key =>
        <button key={key} className={`tab-btn${view === key ? ' active' : ''}`} aria-pressed={view === key} onClick={() => { setView(key); setPage(1); }}>{VIEWS[key]}</button>)}
    </div>
    {query.isLoading && <p role="status">Loading…</p>}
    {query.isError && <p role="alert">{extractApiError(query.error)} <button onClick={() => query.refetch()}>Retry</button></p>}
    {query.data?.data.length === 0 && <p>Nothing here.</p>}
    {query.data?.data.map(item => <Card key={item.public_id} item={item} />)}
    <button disabled={page === 1} onClick={() => setPage(page - 1)}>Previous</button>{' '}
    <button disabled={!query.data || page >= query.data.last_page} onClick={() => setPage(page + 1)}>Next</button>
  </div>;
}
