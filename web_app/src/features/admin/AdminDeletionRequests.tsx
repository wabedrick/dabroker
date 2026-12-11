import { useState } from 'react';
import { Link } from 'react-router-dom';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { adminApi, type DeletionRequest } from '@/api/admin';
import { useAuthStore } from '@/store/authStore';
import { extractApiError, formatDateTime } from '@/lib/utils';

function Review({ item, canDecide }: { item: DeletionRequest; canDecide: boolean }) {
  const [reason, setReason] = useState('');
  const client = useQueryClient();
  const decision = useMutation({
    mutationFn: (status: 'approved' | 'rejected') => adminApi.decideDeletion(item.public_id, status, reason.trim() || undefined),
    onSuccess: () => { for (const key of ['admin-deletions', 'admin-users', 'admin-properties', 'admin-lodgings', 'admin-stats']) void client.invalidateQueries({ queryKey: [key] }); },
  });
  return <section className="card" style={{ padding: 20, marginBottom: 16, overflowWrap: 'anywhere' }}>
    <h3>{item.target_label}</h3><p>{item.target_type} · {item.status} · {item.target_key}</p>
    <p>Requested by {item.requester?.name ?? `account ${item.requested_by}`} · {formatDateTime(item.created_at)}</p>
    <p>{item.reason}</p>
    {item.reviewed_at && <p>Reviewed by {item.reviewer?.name ?? 'super admin'} · {formatDateTime(item.reviewed_at)}{item.decision_reason ? ` · ${item.decision_reason}` : ''}</p>}
    {canDecide && item.status === 'pending' && <>
      <label className="form-group">Decision reason (required to reject)<textarea className="form-control" maxLength={1000} value={reason} onChange={event => setReason(event.target.value)} /></label>
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 10 }}>
        <button className="btn btn-danger" disabled={decision.isPending} onClick={() => { if (confirm(`Approve deletion of ${item.target_label}? This will remove access or publication.`)) decision.mutate('approved'); }}>Approve deletion</button>
        <button className="btn btn-ghost" disabled={decision.isPending || reason.trim().length < 5} onClick={() => decision.mutate('rejected')}>Reject request</button>
      </div>
      {decision.error && <p role="alert">{extractApiError(decision.error)}</p>}
    </>}
  </section>;
}

export default function AdminDeletionRequests() {
  const canDecide = useAuthStore(state => state.user?.roles.includes('super_admin') ?? false);
  const [status, setStatus] = useState('pending');
  const [page, setPage] = useState(1);
  const query = useQuery({ queryKey: ['admin-deletions', status, page], queryFn: () => adminApi.deletions(status, page).then(response => response.data) });
  return <main className="page-content container">
    <Link to="/admin">Admin dashboard</Link><h1>Deletion requests</h1>
    <p>{canDecide ? 'Review the reason and target before approving removal.' : 'Only a super admin can approve or reject these requests.'}</p>
    <label>Status <select value={status} onChange={event => { setStatus(event.target.value); setPage(1); }}>
      {['pending', 'approved', 'rejected', 'all'].map(value => <option key={value}>{value}</option>)}
    </select></label>
    {query.isPending && <p>Loading requests…</p>}
    {query.isError && <button onClick={() => void query.refetch()}>Could not load requests. Retry</button>}
    {query.data?.data.length === 0 && <p>No matching deletion requests.</p>}
    {query.data?.data.map(item => <Review key={item.public_id} item={item} canDecide={canDecide} />)}
    <button disabled={page <= 1} onClick={() => setPage(page - 1)}>Previous</button>
    <button disabled={page >= (query.data?.last_page ?? 1)} onClick={() => setPage(page + 1)}>Next</button>
  </main>;
}
