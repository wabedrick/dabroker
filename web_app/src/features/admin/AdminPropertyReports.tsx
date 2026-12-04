import { useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Link } from 'react-router-dom';
import api from '@/lib/axios';
import { extractApiError } from '@/lib/utils';

interface Report {
  public_id: string;
  property_public_id: string;
  title: string;
  reason: string;
  details?: string;
  status: string;
  resolution?: string;
}

function ReportReview({ report }: { report: Report }) {
  const [status, setStatus] = useState('under_review');
  const [resolution, setResolution] = useState(report.resolution ?? '');
  const client = useQueryClient();
  const save = useMutation({
    mutationFn: () => api.patch('/admin/marketplace/reports/' + report.public_id, { status, resolution }),
    onSuccess: () => client.invalidateQueries({ queryKey: ['property-reports'] }),
  });
  const closed = ['resolved', 'dismissed'].includes(report.status);
  return <section className="card" style={{ padding: 20, marginBottom: 16 }}>
    <h2>{report.title}</h2>
    <p>{report.reason} · {report.status.replaceAll('_', ' ')}</p>
    <p>{report.details}</p>
    <Link to={'/properties/' + report.property_public_id}>View property</Link>
    {closed ? <p>{report.resolution}</p> : <form onSubmit={(event) => { event.preventDefault(); save.mutate(); }}>
      <label>Decision <select value={status} onChange={(event) => setStatus(event.target.value)}>
        <option value="under_review">Under review</option>
        <option value="resolved">Resolved</option>
        <option value="dismissed">Dismissed</option>
      </select></label>
      <label>Investigation notes and resolution <textarea value={resolution} maxLength={1000}
        required={status !== 'under_review'} onChange={(event) => setResolution(event.target.value)} /></label>
      <button className="btn btn-primary" disabled={save.isPending}>Save review</button>
      {save.error && <p role="alert">{extractApiError(save.error)}</p>}
    </form>}
  </section>;
}

export default function AdminPropertyReports() {
  const [page, setPage] = useState(1);
  const reports = useQuery({
    queryKey: ['property-reports', page],
    queryFn: async () => (await api.get<{ data: Report[]; last_page: number }>(
      '/admin/marketplace/reports', { params: { page } })).data,
  });
  return <main className="page-content container">
    <h1>Property reports</h1>
    {reports.isPending && <p>Loading reports…</p>}
    {reports.isError && <button onClick={() => void reports.refetch()}>Could not load reports. Retry</button>}
    {reports.data?.data.length === 0 && <p>No property reports.</p>}
    {reports.data?.data.map((report) => <ReportReview key={report.public_id} report={report} />)}
    <button disabled={page <= 1 || reports.isFetching} onClick={() => setPage(page - 1)}>Previous</button>
    <button disabled={page >= (reports.data?.last_page ?? 1) || reports.isFetching} onClick={() => setPage(page + 1)}>Next</button>
  </main>;
}
