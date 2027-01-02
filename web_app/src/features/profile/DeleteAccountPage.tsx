import React from 'react';
import { useMutation, useQuery } from '@tanstack/react-query';
import { useNavigate } from 'react-router-dom';
import toast from 'react-hot-toast';
import PageHeader from '@/components/ui/PageHeader';
import { RowsLoading } from '@/components/ui/States';
import { safetyApi } from '@/api/safety';
import { extractApiError } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';

export default function DeleteAccountPage() {
  const navigate = useNavigate();
  const logout = useAuthStore((state) => state.logout);
  const [understood, setUnderstood] = React.useState(false);
  const [password, setPassword] = React.useState('');
  const status = useQuery({ queryKey: ['account-deletion'], queryFn: safetyApi.deletionStatus, gcTime: 0 });
  const remove = useMutation({
    mutationFn: () => safetyApi.deleteAccount(password),
    onSuccess: () => {
      logout();
      localStorage.clear();
      sessionStorage.clear();
      navigate('/', { replace: true });
      toast.success('Your account has been deleted.');
    },
  });

  function submit(event: React.FormEvent) {
    event.preventDefault();
    if (!remove.isPending && window.confirm("Delete your account for good? This can't be undone.")) remove.mutate();
  }

  return (
    <div className="page-content page-enter"><div className="container narrow prose">
      <PageHeader back="/profile" title="Delete account" />
      {status.isPending && <RowsLoading rows={2} />}
      {status.isError && <button className="btn btn-secondary" onClick={() => void status.refetch()}>Could not check your account. Retry</button>}
      {status.data && <>
        <h2>What is deleted</h2>
        <ul>
          <li>Your name, email, phone number, photo and password</li>
          <li>Your listings and their photos</li>
          <li>Your identity and ownership documents</li>
          <li>Your messages, reviews and saved listings</li>
          <li>Your sign-in on every device</li>
        </ul>
        <h2>What we must keep</h2>
        <ul>
          <li>Bookings, payments, refunds, payouts and auction bids, for {status.data.retention_years} years, under "Deleted user"</li>
          <li>Our decisions on reports about breaking the rules</li>
        </ul>
        <p>Unpaid bookings are cancelled. You can't get the account back.</p>
        {status.data.can_delete ? (
          <form onSubmit={submit} style={{ marginTop: 20 }}>
            <label style={{ display: 'flex', gap: 10, marginBottom: 16 }}>
              <input type="checkbox" checked={understood} disabled={remove.isPending} onChange={(event) => setUnderstood(event.target.checked)} />
              I understand that my account and data are deleted for good.
            </label>
            <label className="form-label">Your password
              <input type="password" className="form-control" autoComplete="current-password" value={password}
                readOnly={remove.isPending} onChange={(event) => setPassword(event.target.value)} />
            </label>
            {remove.error && <p role="alert" className="form-error">{extractApiError(remove.error)}</p>}
            <button className="btn btn-danger" style={{ marginTop: 16 }} disabled={!understood || !password || remove.isPending}>
              {remove.isPending ? 'Deleting…' : 'Delete my account'}
            </button>
          </form>
        ) : (
          <div role="alert" className="card" style={{ padding: 20, marginTop: 20 }}>
            <strong>Your account can't be deleted yet</strong>
            <ul>{status.data.blockers.map((reason) => <li key={reason}>{reason}</li>)}</ul>
          </div>
        )}
      </>}
    </div></div>
  );
}
