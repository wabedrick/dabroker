import React from 'react';
import { Flag } from 'lucide-react';
import { useNavigate } from 'react-router-dom';
import toast from 'react-hot-toast';
import { safetyApi } from '@/api/safety';
import { canSendReport, reportLabels, reportReasons, type ReportReason, type ReportType } from '@/lib/reporting';
import { extractApiError } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';
import Dialog from './Dialog';

/** Reports one listing, photo, person, message or review to our moderators. */
export default function ReportButton({ type, id, label, iconOnly = false }: {
  type: ReportType; id: string | number; label?: string; iconOnly?: boolean;
}) {
  const navigate = useNavigate();
  const signedIn = useAuthStore((state) => state.user !== null);
  const [open, setOpen] = React.useState(false);
  const text = label ?? `Report ${reportLabels[type]}`;
  return (
    <>
      <button type="button" className={iconOnly ? 'icon-btn' : 'btn btn-ghost btn-sm'} aria-label={text} title={text}
        onClick={() => (signedIn ? setOpen(true) : navigate('/auth/login'))}>
        <Flag size={iconOnly ? 16 : 14} />{!iconOnly && ` ${text}`}
      </button>
      {open && <ReportDialog type={type} id={id} onClose={() => setOpen(false)} />}
    </>
  );
}

function ReportDialog({ type, id, onClose }: { type: ReportType; id: string | number; onClose: () => void }) {
  const [reason, setReason] = React.useState<ReportReason | ''>('');
  const [details, setDetails] = React.useState('');
  const [error, setError] = React.useState('');
  const [busy, setBusy] = React.useState(false);

  async function send(event: React.FormEvent) {
    event.preventDefault();
    if (busy || !reason) return;
    setBusy(true);
    setError('');
    try {
      toast.success(await safetyApi.report(type, id, reason, details));
      onClose();
    } catch (failure) {
      setError(extractApiError(failure));
      setBusy(false);
    }
  }

  return (
    <Dialog title={`Report this ${reportLabels[type]}`} busy={busy} onClose={onClose}>
      <form onSubmit={send}>
        <p style={{ marginBottom: 12 }}>Our team reviews every report. The person is not told who reported them.</p>
        <fieldset disabled={busy} style={{ border: 'none', padding: 0 }}>
          <legend className="form-label">What is wrong?</legend>
          {(Object.keys(reportReasons) as ReportReason[]).map((key) => (
            <label key={key} style={{ display: 'flex', gap: 10, padding: '6px 0' }}>
              <input type="radio" name="reason" value={key} checked={reason === key} onChange={() => setReason(key)} />
              {reportReasons[key]}
            </label>
          ))}
          <label className="form-label" style={{ display: 'block', marginTop: 12 }}>
            {reason === 'other' ? 'Tell us what is wrong' : 'Details (optional)'}
            <textarea className="form-control" rows={3} maxLength={1500} value={details}
              onChange={(event) => setDetails(event.target.value)} />
          </label>
        </fieldset>
        {error && <p role="alert" className="form-error">{error}</p>}
        <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 12, marginTop: 16 }}>
          <button type="button" className="btn btn-ghost" disabled={busy} onClick={onClose}>Cancel</button>
          <button type="submit" className="btn btn-primary" disabled={busy || !canSendReport(reason, details)}>
            {busy ? 'Sending…' : 'Send report'}
          </button>
        </div>
      </form>
    </Dialog>
  );
}
