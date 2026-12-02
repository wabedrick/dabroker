import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import { ArrowLeft } from 'lucide-react';
import { useNavigate } from 'react-router-dom';
import { notificationsApi } from '@/api/inquiries';
import toast from 'react-hot-toast';
import type { NotificationPreferences } from '@/types';

const PREF_LABELS: Record<keyof NotificationPreferences, string> = {
  new_inquiry: 'New inquiry on my property',
  new_message: 'New message in a conversation',
  booking_approved: 'Booking approved',
  booking_rejected: 'Booking rejected',
  new_favorite: 'Someone favorites my property',
  price_change: 'Price changes on saved properties',
};

export default function NotifPrefsPage() {
  const navigate = useNavigate();
  const qc = useQueryClient();

  const { data: prefs, isLoading } = useQuery({
    queryKey: ['notif-prefs'],
    queryFn: () => notificationsApi.getPreferences().then((r) => r.data),
  });

  const { mutate: update } = useMutation({
    mutationFn: (data: Partial<NotificationPreferences>) =>
      notificationsApi.updatePreferences(data).then((r) => r.data),
    onSuccess: (updated) => {
      qc.setQueryData(['notif-prefs'], updated);
      toast.success('Preferences saved');
    },
    onError: () => toast.error('Failed to update'),
  });

  function toggle(key: keyof NotificationPreferences) {
    if (!prefs) return;
    update({ [key]: !prefs[key] });
  }

  return (
    <div className="page-content page-enter">
      <div className="container" style={{ maxWidth: 560 }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '24px 0 20px' }}>
          <button className="icon-btn" onClick={() => navigate(-1)}><ArrowLeft size={18} /></button>
          <h1 style={{ fontSize: '1.5rem' }}>Notification Settings</h1>
        </div>

        <div className="card" style={{ overflow: 'hidden' }}>
          {isLoading ? (
            Array.from({ length: 6 }).map((_, i) => (
              <div key={i} style={{ display: 'flex', alignItems: 'center', padding: '16px 20px', gap: 14, borderBottom: i < 5 ? '1px solid var(--color-border-subtle)' : 'none' }}>
                <div className="skeleton" style={{ height: 14, flex: 1 }} />
                <div className="skeleton" style={{ width: 44, height: 24, borderRadius: 12 }} />
              </div>
            ))
          ) : prefs ? (
            (Object.keys(PREF_LABELS) as (keyof NotificationPreferences)[]).map((key, i, arr) => (
              <div key={key} style={{ display: 'flex', alignItems: 'center', padding: '16px 20px', gap: 14, borderBottom: i < arr.length - 1 ? '1px solid var(--color-border-subtle)' : 'none' }}>
                <span style={{ flex: 1, fontWeight: 500, fontSize: '0.9rem' }}>{PREF_LABELS[key]}</span>
                <label style={{ position: 'relative', display: 'inline-block', width: 44, height: 24, cursor: 'pointer' }}>
                  <input type="checkbox" checked={prefs[key]} onChange={() => toggle(key)} style={{ opacity: 0, width: 0, height: 0 }} id={`notif-${key}`} />
                  <span style={{ position: 'absolute', cursor: 'pointer', inset: 0, background: prefs[key] ? 'var(--color-primary)' : 'var(--color-surface-3)', borderRadius: 12, transition: 'background 0.25s ease' }}>
                    <span style={{ position: 'absolute', height: 18, width: 18, left: prefs[key] ? 22 : 4, bottom: 3, background: '#fff', borderRadius: '50%', transition: 'left 0.25s ease' }} />
                  </span>
                </label>
              </div>
            ))
          ) : null}
        </div>
      </div>
    </div>
  );
}
