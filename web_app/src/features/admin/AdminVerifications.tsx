import { useState } from 'react';
import { Link } from 'react-router-dom';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import api from '@/lib/axios';
import { extractApiError } from '@/lib/utils';

interface Verification {
  id: string;
  kind: string;
  status: string;
  submitted_by: number;
  applicant?: { id: number; name: string; email: string };
  property_id?: number;
  lodging_id?: number;
  organization_id?: number;
  notes?: string;
  documents: string[];
  listing?: { id: string; title: string; country: string; city: string; address?: string };
  possible_duplicates: Array<{ public_id: string; title: string }>;
}

function CaseReview({ item }: { item: Verification }) {
  const client = useQueryClient();
  const [status, setStatus] = useState('under_review');
  const [reason, setReason] = useState('');
  const [location, setLocation] = useState(false);
  const [inspectionDocument, setInspectionDocument] = useState('');
  const [inspectedOn, setInspectedOn] = useState('');
  const [downloadError, setDownloadError] = useState('');
  const decisions = item.status === 'pending'
    ? ['under_review', 'approved', 'rejected']
    : item.status === 'under_review' ? ['approved', 'rejected']
      : item.status === 'approved' ? ['suspended'] : [];
  const selected = decisions.includes(status) ? status : decisions[0];
  const submit = useMutation({
    mutationFn: () => api.patch('/admin/marketplace/verifications/' + item.id, {
      status: selected, reason: reason.trim() || undefined, location_confirmed: location,
      ...(selected === 'approved' && inspectionDocument && { inspection_document: inspectionDocument, inspected_on: inspectedOn }),
    }),
    onSuccess: () => client.invalidateQueries({ queryKey: ['marketplace-verifications'] }),
  });

  async function download(document: string) {
    setDownloadError('');
    try {
      const response = await api.get<Blob>('/admin/marketplace/verifications/' + item.id + '/documents/' + document,
        { responseType: 'blob' });
      const url = URL.createObjectURL(response.data);
      const link = window.document.createElement('a');
      link.href = url;
      const disposition: unknown = response.headers['content-disposition'];
      const filename = typeof disposition === 'string' ? /filename="(evidence-[\w.-]+)"/.exec(disposition)?.[1] : undefined;
      link.download = filename ?? 'verification-evidence-' + document + '.bin';
      link.click();
      window.setTimeout(() => URL.revokeObjectURL(url), 2000);
    } catch {
      setDownloadError('Evidence could not be downloaded.');
    }
  }

  return <section className="card" style={{ padding: 20, marginBottom: 16 }}>
    <h3>{item.kind} · {item.status.replaceAll('_', ' ')}</h3>
    <p>Submitted by {item.applicant ? `${item.applicant.name} (${item.applicant.email})` : `account ${item.submitted_by}`}{item.property_id ? ' · Property ' + item.property_id : ''}
      {item.lodging_id ? ' · Lodging ' + item.lodging_id : ''}{item.organization_id ? ' · Organization ' + item.organization_id : ''}</p>
    {item.listing && <p>{item.listing.title} · {item.listing.address || item.listing.city}, {item.listing.country}</p>}
    {item.possible_duplicates.length > 0 && <details>
      <summary>Possible matching addresses ({item.possible_duplicates.length})</summary>
      <ul>{item.possible_duplicates.map((candidate) => <li key={candidate.public_id}>
        {candidate.title} ({candidate.public_id})
      </li>)}</ul>
    </details>}
    {item.notes && <p>{item.notes}</p>}
    {item.documents.map((document, index) => <button key={document} className="btn btn-ghost"
      onClick={() => void download(document)}>Download evidence {index + 1}</button>)}
    {downloadError && <p role="alert">{downloadError}</p>}
    {decisions.length > 0 && <form onSubmit={(event) => { event.preventDefault(); submit.mutate(); }}>
      <label>Decision <select value={selected} onChange={(event) => setStatus(event.target.value)}>
        {decisions.map((decision) => <option key={decision} value={decision}>{decision.replaceAll('_', ' ')}</option>)}
      </select></label>
      <label className="form-group">Reason <textarea className="form-control" value={reason}
        required={selected === 'rejected' || selected === 'suspended'} onChange={(event) => setReason(event.target.value)} /></label>
      {item.kind === 'ownership' && selected === 'approved' && <label>
        <input type="checkbox" required checked={location} onChange={(event) => setLocation(event.target.checked)} />
        Evidence reviewed and listing location confirmed
      </label>}
      {item.kind === 'ownership' && selected === 'approved' && <div>
        <label>Physical inspection report <select value={inspectionDocument} onChange={(event) => setInspectionDocument(event.target.value)}>
          <option value="">No documented site visit</option>
          {item.documents.map((id, index) => <option key={id} value={id}>Evidence {index + 1}</option>)}
        </select></label>
        {inspectionDocument && <label>Site visit date on the report <input required type="date" value={inspectedOn}
          onChange={(event) => setInspectedOn(event.target.value)} /></label>}
      </div>}
      <button className="btn btn-primary" disabled={submit.isPending} type="submit">Save decision</button>
      {submit.error && <p role="alert">{extractApiError(submit.error)}</p>}
    </form>}
  </section>;
}

export default function AdminVerifications() {
  const [page, setPage] = useState(1);
  const [status, setStatus] = useState('pending');
  const [kind, setKind] = useState('identity');
  const cases = useQuery({
    queryKey: ['marketplace-verifications', page, status, kind],
    queryFn: async () => (await api.get<{ data: Verification[]; last_page: number }>(
      '/admin/marketplace/verifications', { params: { page, status: status || undefined, kind: kind || undefined } },
    )).data,
  });

  return <main className="page-content container">
    <h1>Owner and marketplace verification</h1>
    <p>Review the owner's identity evidence and approve their account once. Their eligible pending properties are released automatically.</p>
    <Link to="/admin/property-reports">Investigate property reports</Link>
    <label>Review type <select value={kind} onChange={event => { setKind(event.target.value); setPage(1); }}>
      <option value="identity">Owner identity</option><option value="">All review types</option>
      {['ownership', 'organization', 'authorization'].map(value => <option key={value}>{value}</option>)}
    </select></label>
    <label>Status <select value={status} onChange={(event) => { setStatus(event.target.value); setPage(1); }}>
      <option value="">All statuses</option>
      {['pending', 'under_review', 'approved', 'rejected', 'expired', 'suspended'].map((value) =>
        <option key={value} value={value}>{value.replaceAll('_', ' ')}</option>)}
    </select></label>
    {cases.isPending && <p>Loading verification requests…</p>}
    {cases.isError && <button onClick={() => void cases.refetch()}>Could not load requests. Retry</button>}
    {cases.data?.data.length === 0 && <p>No verification requests match this status.</p>}
    {cases.data?.data.map((item) => <CaseReview key={item.id} item={item} />)}
    <button disabled={page <= 1} onClick={() => setPage(page - 1)}>Previous</button>
    <button disabled={page >= (cases.data?.last_page ?? 1)} onClick={() => setPage(page + 1)}>Next</button>
  </main>;
}
