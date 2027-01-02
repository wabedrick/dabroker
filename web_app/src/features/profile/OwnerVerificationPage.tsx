import { useEffect, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import api from '@/lib/axios';
import PageHeader from '@/components/ui/PageHeader';
import { RowsLoading } from '@/components/ui/States';
import { extractApiError } from '@/lib/utils';
import { submitOwnerVerification } from './ownerVerification';

interface VerificationState {
  owner_verified: boolean;
  evidence_policy: { version: string; retention_days: number };
  data: { id: string; kind: string; status: string; decision_reason?: string }[];
}

export default function OwnerVerificationPage() {
  const [files, setFiles] = useState<File[]>([]);
  const [updateIdentity, setUpdateIdentity] = useState(false);
  const [consent, setConsent] = useState(false);
  const client = useQueryClient();
  const query = useQuery({
    queryKey: ['owner-verification'],
    queryFn: () => api.get<VerificationState>('/marketplace/verifications').then(r => r.data),
    refetchInterval: 30000,
  });
  useEffect(() => { setConsent(false); }, [query.data?.evidence_policy.version, query.data?.evidence_policy.retention_days]);
  useEffect(() => { if (query.data?.owner_verified) client.invalidateQueries({ queryKey: ['owner-properties'] }); }, [query.data?.owner_verified, client]);
  const submit = useMutation({
    mutationFn: async () => {
      const policy = query.data!.evidence_policy;
      await submitOwnerVerification(api, policy.version, files);
    },
    onError: () => { setConsent(false); client.invalidateQueries({ queryKey: ['owner-verification'] }); },
    onSuccess: () => {
      setFiles([]);
      setUpdateIdentity(false);
      setConsent(false);
      client.invalidateQueries({ queryKey: ['owner-verification'] });
      client.invalidateQueries({ queryKey: ['owner-properties'] });
    },
  });
  const identity = query.data?.data.filter(item => item.kind === 'identity') ?? [];
  const pending = identity[0]?.status === 'pending' || identity[0]?.status === 'under_review';
  const validFiles = files.length >= 1 && files.length <= 4 && files.every(file =>
    ['application/pdf', 'image/jpeg', 'image/png'].includes(file.type) && file.size > 0 && file.size <= 5 * 1024 * 1024);

  return <div className="page-content page-enter"><div className="container narrow prose">
    <PageHeader back="/profile" title="My owner verification" />
    <p>Submit your own documents for administrator review and check your request status here.</p>
    <p>Verify your owner account once. After approval, new properties are approved automatically, subject to your listing allowance and organization authorization.</p>
    <p>You also need this approval to bid in auctions.</p>
    <p>Basic verification is free. Owner verification does not mean each property has been physically inspected.</p>
    <p>Upload clear identity evidence, such as a national ID or passport, with a name matching your profile. Submit the request for administrator review and check the status here.</p>
    {query.isLoading ? <RowsLoading rows={1} /> : query.isError ?
      <button className="btn btn-secondary" onClick={() => query.refetch()}>Could not load verification. Retry</button> :
      query.data?.owner_verified && !updateIdentity ? <div className="card pad">Your owner account is verified. You do not need to submit owner evidence for every property.
        <button className="btn btn-secondary" onClick={() => setUpdateIdentity(true)}>Update identity documents (optional)</button>
      </div> :
        pending ? <p className="notice warning">Your owner verification is {identity[0].status.replace('_', ' ')}. Your properties remain pending until approval.</p> :
          <form className="card pad" onSubmit={event => { event.preventDefault(); if (consent && validFiles) submit.mutate(); }}>
            <label className="form-label" htmlFor="owner-documents">Identity evidence (1–4 files, up to 5 MB each)</label>
            <input id="owner-documents" type="file" accept="application/pdf,image/jpeg,image/png" multiple disabled={submit.isPending}
              onChange={event => { setFiles(Array.from(event.target.files ?? [])); setConsent(false); }} />
            {files.length > 0 && !validFiles && <p role="alert">Choose 1–4 PDF, JPG or PNG files, up to 5 MB each.</p>}
            <label style={{ display: 'block', margin: '20px 0' }}>
              <input type="checkbox" checked={consent} disabled={submit.isPending} onChange={event => setConsent(event.target.checked)} /> I agree to storing these files privately for verification and review.
            </label>
            <p>Evidence is retained for {query.data?.evidence_policy.retention_days} days from submission. Review decisions remain on record.</p>
            {submit.isError && <p role="alert">{extractApiError(submit.error)}</p>}
            <button className="btn btn-primary" disabled={!consent || !validFiles || submit.isPending || !query.data?.evidence_policy}>
              {submit.isPending ? 'Submitting…' : 'Submit owner verification'}
            </button>
          </form>}
    {identity.length > 0 && <section><h2>Verification history</h2>
      {identity.map(item => <p key={item.id}>{item.status.replace('_', ' ')}{item.decision_reason ? ` — ${item.decision_reason}` : ''}</p>)}
    </section>}
  </div></div>;
}
