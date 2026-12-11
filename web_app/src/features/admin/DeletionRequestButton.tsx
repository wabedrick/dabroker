import { useEffect, useRef, useState } from 'react';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import { adminApi } from '@/api/admin';
import { extractApiError } from '@/lib/utils';
import toast from 'react-hot-toast';

export default function DeletionRequestButton({ kind, targetKey, label }: { kind: 'user' | 'property' | 'lodging'; targetKey: string; label: string }) {
  const [open, setOpen] = useState(false);
  const [reason, setReason] = useState('');
  const dialog = useRef<HTMLDialogElement>(null);
  const client = useQueryClient();
  const request = useMutation({
    mutationFn: () => adminApi.requestDeletion(kind, targetKey, reason.trim()),
    onSuccess: () => {
      toast.success('Deletion requested. Awaiting super-admin approval.');
      setOpen(false); setReason('');
      void client.invalidateQueries({ queryKey: ['admin-deletions'] });
    },
  });
  useEffect(() => { if (open && dialog.current && !dialog.current.open) dialog.current.showModal(); }, [open]);
  return <>
    <button className="btn btn-ghost btn-sm" onClick={() => setOpen(true)}>Request deletion</button>
    {open && <dialog ref={dialog} onCancel={event => { event.preventDefault(); if (!request.isPending) setOpen(false); }} aria-label="Request deletion" style={{ position: 'fixed', inset: 0, zIndex: 1000, margin: 'auto', width: 'min(480px, 92vw)', maxHeight: '85dvh', overflowY: 'auto', padding: 24, borderRadius: 16, background: 'var(--color-surface)', color: 'var(--color-text)', border: '1px solid var(--color-border)' }}>
      <form onSubmit={event => { event.preventDefault(); request.mutate(); }}>
        <h3>Request deletion</h3><p>{label}</p>
        <p>The record stays available until a super admin approves this request.</p>
        <label className="form-group">Reason<textarea autoFocus className="form-control" required minLength={5} maxLength={1000} value={reason} onChange={event => setReason(event.target.value)} /></label>
        {request.error && <p role="alert">{extractApiError(request.error)}</p>}
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 10 }}>
          <button type="button" className="btn btn-ghost" disabled={request.isPending} onClick={() => setOpen(false)}>Cancel</button>
          <button className="btn btn-danger" disabled={request.isPending || reason.trim().length < 5}>Submit request</button>
        </div>
      </form>
    </dialog>}
  </>;
}
