import React from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Link } from 'react-router-dom';
import { safetyApi, type ContentReport } from '@/api/safety';
import { moderationDecisions, reportLabels, type ModerationDecision } from '@/lib/reporting';
import { capitalize, extractApiError, formatDateTime } from '@/lib/utils';

const words = (value: string) => capitalize(value.replaceAll('_', ' '));

function ReportReview({ report }: { report: ContentReport }) {
  const [decision, setDecision] = React.useState<ModerationDecision>('under_review');
  const [resolution, setResolution] = React.useState('');
  const client = useQueryClient();
  const { status, action } = moderationDecisions[decision];
  const save = useMutation({
    mutationFn: () => safetyApi.review(report.public_id, { status, action, ...(resolution.trim() ? { resolution: resolution.trim() } : {}) }),
    onSuccess: () => client.invalidateQueries({ queryKey: ['content-reports'] }),
  });
  const closed = report.status === 'resolved' || report.status === 'dismissed';
  const { content, author } = report;
  const listing = { property: '/properties/', lodging: '/lodgings/' }[report.subject_type as string];
  return <section className="card" style={{ padding: 20, marginBottom: 16 }}>
    <h2 style={{ fontSize: '1.1rem' }}>{words(reportLabels[report.subject_type])} · {words(report.reason)}</h2>
    <p>{words(report.status)}{report.created_at && ` · ${formatDateTime(report.created_at)}`} · by {report.reporter ?? 'a deleted account'}</p>
    {report.details && <blockquote style={{ margin: '12px 0' }}>“{report.details}”</blockquote>}
    {content.image_url && <img src={content.image_url} alt="Reported content" style={{ maxHeight: 200, borderRadius: 8 }} />}
    {content.title && <p><strong>{content.title}</strong></p>}
    {content.text && <p style={{ whiteSpace: 'pre-wrap' }}>{content.text}</p>}
    {listing && content.public_id && <Link to={listing + content.public_id}>View listing</Link>}
    {author && <p>Posted by {author.name} ({author.status}){author.reports > 1 && ` · ${author.reports} reports`}</p>}
    {closed ? <p>{[report.reviewer && `Closed by ${report.reviewer}`,
      report.action_taken && report.action_taken !== 'none' && words(report.action_taken), report.resolution].filter(Boolean).join(' · ')}</p>
      : <form onSubmit={(event) => { event.preventDefault(); save.mutate(); }}>
        <label className="form-label">Decision
          <select className="form-control" value={decision} onChange={(event) => setDecision(event.target.value as ModerationDecision)}>
            {(Object.keys(moderationDecisions) as ModerationDecision[]).map((key) => <option key={key} value={key}>
              {report.subject_type === 'user' ? moderationDecisions[key].label.replace('the content', 'their photo and bio') : moderationDecisions[key].label}
            </option>)}
          </select>
        </label>
        {status !== 'under_review' && <label className="form-label">Reason for this decision
          <textarea className="form-control" value={resolution} maxLength={1000} required onChange={(event) => setResolution(event.target.value)} />
        </label>}
        <button className="btn btn-primary" style={{ marginTop: 12 }} disabled={save.isPending}>Save decision</button>
        {save.error && <p role="alert" className="form-error">{extractApiError(save.error)}</p>}
      </form>}
  </section>;
}

/** The queue staff work through: everything people reported. */
export default function AdminReports() {
  const [view, setView] = React.useState<'open' | 'closed'>('open');
  const [page, setPage] = React.useState(1);
  const reports = useQuery({ queryKey: ['content-reports', view, page], queryFn: () => safetyApi.reports(view, page) });
  return <main className="page-content container">
    <h1>Reports</h1>
    <div style={{ display: 'flex', gap: 8, margin: '16px 0' }}>
      {(['open', 'closed'] as const).map((option) => <button key={option} aria-pressed={view === option}
        className={`btn btn-sm ${view === option ? 'btn-primary' : 'btn-secondary'}`}
        onClick={() => { setView(option); setPage(1); }}>{words(option)}</button>)}
    </div>
    {reports.isPending && <p>Loading reports…</p>}
    {reports.isError && <button onClick={() => void reports.refetch()}>Could not load reports. Retry</button>}
    {reports.data?.data.length === 0 && <p>{view === 'open' ? 'Nothing is waiting for review.' : 'No closed reports.'}</p>}
    {reports.data?.data.map((report) => <ReportReview key={report.public_id} report={report} />)}
    <button disabled={page <= 1 || reports.isFetching} onClick={() => setPage(page - 1)}>Previous</button>
    <button disabled={page >= (reports.data?.last_page ?? 1) || reports.isFetching} onClick={() => setPage(page + 1)}>Next</button>
  </main>;
}
