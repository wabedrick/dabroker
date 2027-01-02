import React from 'react';
import { Ban } from 'lucide-react';
import { useNavigate } from 'react-router-dom';
import toast from 'react-hot-toast';
import { safetyApi } from '@/api/safety';
import { queryClient } from '@/lib/queryClient';
import { extractApiError } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';
import Dialog from './Dialog';

/** Blocks someone after a confirmation, then leaves their page. */
export default function BlockButton({ userId, name, iconOnly = false }: { userId: number; name: string; iconOnly?: boolean }) {
  const navigate = useNavigate();
  const signedIn = useAuthStore((state) => state.user !== null);
  const [open, setOpen] = React.useState(false);
  const [busy, setBusy] = React.useState(false);

  async function block() {
    setBusy(true);
    try {
      await safetyApi.block(userId);
    } catch (error) {
      toast.error(extractApiError(error));
      setBusy(false);
      return;
    }
    toast.success(`${name} is blocked.`);
    navigate('/profile/blocked', { replace: true });
    void queryClient.invalidateQueries();
  }

  return (
    <>
      <button type="button" className={iconOnly ? 'icon-btn' : 'btn btn-ghost btn-sm'} aria-label={`Block ${name}`} title={`Block ${name}`} onClick={() => (signedIn ? setOpen(true) : navigate('/auth/login'))}>
        <Ban size={iconOnly ? 16 : 14} />{!iconOnly && ` Block ${name}`}
      </button>
      {open && (
        <Dialog title={`Block ${name}?`} busy={busy} onClose={() => setOpen(false)}>
          <p>You won't be able to message each other, make new bookings with each other or see each other's listings. They are not told. You can undo this in your profile.</p>
          <div style={{ display: 'flex', justifyContent: 'flex-end', gap: 12, marginTop: 16 }}>
            <button type="button" className="btn btn-ghost" disabled={busy} onClick={() => setOpen(false)}>Cancel</button>
            <button type="button" className="btn btn-danger" disabled={busy} onClick={() => void block()}>{busy ? 'Blocking…' : 'Block'}</button>
          </div>
        </Dialog>
      )}
    </>
  );
}
