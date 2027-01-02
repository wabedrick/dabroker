import React from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import toast from 'react-hot-toast';
import { ownerApi } from '@/api/owner';
import PageHeader from '@/components/ui/PageHeader';
import { ErrorState, RowsLoading } from '@/components/ui/States';
import { payoutNumberProblem, type PayoutMethod } from '@/lib/payoutAccount';
import { extractApiError } from '@/lib/utils';
import type { PayoutAccount } from '@/types';

export default function PayoutAccountPage() {
  const { data, isLoading, isError, error, refetch } = useQuery({ queryKey: ['payout-account'], queryFn: ownerApi.payoutAccount, retry: false });
  return (
    <div className="page-content page-enter"><div className="container narrow">
      <PageHeader back="/owner" title="Payout details" subtitle="Where we send the money for your bookings" />
      {isLoading ? <RowsLoading rows={2} /> : isError ? <ErrorState title="Payout details are not available" error={error} retry={() => void refetch()} /> : <PayoutForm saved={data ?? null} />}
    </div></div>
  );
}

function PayoutForm({ saved }: { saved: PayoutAccount | null }) {
  const queryClient = useQueryClient();
  const [method, setMethod] = React.useState<PayoutMethod>(saved?.method ?? 'mobile_money');
  const [problem, setProblem] = React.useState<string | null>(null);
  const mobile = method === 'mobile_money';
  const save = useMutation({
    mutationFn: ownerApi.savePayoutAccount,
    onSuccess: () => { toast.success('Payout details saved.'); void queryClient.invalidateQueries({ queryKey: ['payout-account'] }); void queryClient.invalidateQueries({ queryKey: ['booking'] }); },
    onError: (error) => setProblem(extractApiError(error)),
  });
  function submit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const fields = Object.fromEntries(new FormData(event.currentTarget)) as Record<'provider' | 'account_name' | 'account_number', string>;
    const found = payoutNumberProblem(method, fields.account_number);
    setProblem(found);
    if (!found) save.mutate({ method, provider: fields.provider.trim(), account_name: fields.account_name.trim(), account_number: fields.account_number.trim() });
  }
  return (
    <form className="card pad stack" onSubmit={submit} key={saved?.account_number}>
      {saved && <p className="notice">Saved now: {saved.provider}, {saved.account_name}, {saved.account_number}. Fill in the form to replace it.</p>}
      <div className="segments" role="group" aria-label="How you are paid">
        <button type="button" aria-pressed={mobile} onClick={() => setMethod('mobile_money')}>Mobile money</button>
        <button type="button" aria-pressed={!mobile} onClick={() => setMethod('bank')}>Bank</button>
      </div>
      <label className="form-label">{mobile ? 'Network' : 'Bank name'}<input name="provider" className="form-control" required maxLength={80} placeholder={mobile ? 'MTN or Airtel' : ''} defaultValue={saved?.method === method ? saved.provider : ''} /></label>
      <label className="form-label">Name on the account<input name="account_name" className="form-control" required maxLength={120} autoComplete="name" defaultValue={saved?.account_name ?? ''} /></label>
      <label className="form-label">{mobile ? 'Phone number' : 'Account number'}<input name="account_number" className="form-control" required maxLength={40} inputMode={mobile ? 'tel' : 'text'} autoComplete="off" /></label>
      {problem && <p role="alert" className="form-error">{problem}</p>}
      <button type="submit" className="btn btn-primary" disabled={save.isPending}>{save.isPending ? 'Saving…' : 'Save payout details'}</button>
    </form>
  );
}
