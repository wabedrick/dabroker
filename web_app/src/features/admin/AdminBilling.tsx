import React from 'react';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import api from '@/lib/axios';
import { extractApiError } from '@/lib/utils';

interface Payment { public_id: string; purpose: string; provider: string; currency: string; currency_decimals: number; amount_minor: number; refunded_minor: number; status: string }
function money(amount: number, payment: Payment) {
  const digits = String(amount).padStart(payment.currency_decimals + 1, '0');
  return `${payment.currency} ${payment.currency_decimals ? `${digits.slice(0, -payment.currency_decimals)}.${digits.slice(-payment.currency_decimals)}` : digits}`;
}
function Refund({ payment }: { payment: Payment }) {
  const [amount, setAmount] = React.useState('');
  const [reason, setReason] = React.useState('');
  const keys = React.useRef(new Map<string, string>());
  const client = useQueryClient();
  const mutation = useMutation({ mutationFn: async () => {
    const parts = amount.trim().split('.');
    if (!/^\d+(\.\d+)?$/.test(amount.trim()) || (parts[1]?.length ?? 0) > payment.currency_decimals) throw new Error('Enter an amount using the currency’s supported decimal places.');
    const minor = Number(parts[0] + (parts[1] ?? '').padEnd(payment.currency_decimals, '0'));
    if (!Number.isSafeInteger(minor) || minor < 1 || minor > payment.amount_minor - payment.refunded_minor) throw new Error('Enter an amount within the remaining paid balance.');
    const request = `${amount}/${reason}`;
    if (!keys.current.has(request)) keys.current.set(request, crypto.randomUUID());
    await api.post(`/admin/marketplace/payments/${payment.public_id}/refunds`, {
      amount_minor: minor, reason, idempotency_key: keys.current.get(request),
    });
  }, onSuccess: () => { setAmount(''); setReason(''); client.invalidateQueries({ queryKey: ['admin-billing'] }); } });
  if (payment.provider !== 'mock' || !['paid', 'partially_refunded'].includes(payment.status)) return null;
  return <form onSubmit={e => { e.preventDefault(); if (confirm('Record this development refund? No real money will move.')) mutation.mutate(); }}>
    <label>Refund amount ({payment.currency}) <input inputMode="decimal" required value={amount} onChange={e => setAmount(e.target.value)} disabled={mutation.isPending} /></label>
    <label>Reason <input required maxLength={500} value={reason} onChange={e => setReason(e.target.value)} disabled={mutation.isPending} /></label>
    <button disabled={mutation.isPending}>Record test refund</button>
    {mutation.isError && <p role="alert">{extractApiError(mutation.error)}</p>}
  </form>;
}
export default function AdminBilling() {
  const [page, setPage] = React.useState(1);
  const query = useQuery({ queryKey: ['admin-billing', page], queryFn: () => api.get<{ data: Payment[]; last_page: number }>('/admin/marketplace/payments', { params: { page } }).then(r => r.data) });
  return <div className="container" style={{ padding: 24 }}>
    <h1>Billing records</h1><p>Records marked “mock”, “sandbox” or “test” represent no real charge. Refund controls only work with development billing enabled. Financial record access is audited.</p>
    {query.isLoading && <p role="status">Loading billing…</p>}
    {query.isError && <p role="alert">{extractApiError(query.error)} <button onClick={() => query.refetch()}>Retry</button></p>}
    {query.data?.data.length === 0 && <p>No payment records yet.</p>}
    {query.data?.data.map(payment => <article className="card" key={payment.public_id} style={{ padding: 16, marginBottom: 12 }}>
      <h2>{payment.purpose} · {payment.status}</h2><p>{payment.public_id} · {payment.provider}</p>
      <p>Original amount: {money(payment.amount_minor, payment)} · Refunded: {money(payment.refunded_minor, payment)}</p>
      <Refund payment={payment} />
    </article>)}
    <button disabled={page === 1} onClick={() => setPage(page - 1)}>Previous</button>
    <button disabled={!query.data || page >= query.data.last_page} onClick={() => setPage(page + 1)}>Next</button>
  </div>;
}
