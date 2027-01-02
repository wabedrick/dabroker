import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import toast from 'react-hot-toast';
import { notificationsApi } from '@/api/inquiries';
import PageHeader from '@/components/ui/PageHeader';
import { ErrorState, RowsLoading } from '@/components/ui/States';
import { extractApiError } from '@/lib/utils';
import type { NotificationPreferences } from '@/types';

const groups: Record<keyof NotificationPreferences, { title: string; text: string }> = {
  inquiries: { title: 'Messages', text: 'When someone writes to you.' },
  favorites: { title: 'Saved listings', text: 'When someone saves one of your properties.' },
};
const channels = { push: 'On your phone', email: 'By email' } as const;

export default function NotifPrefsPage() {
  const queryClient = useQueryClient();
  const key = ['notif-prefs'];
  const { data, isLoading, error, refetch } = useQuery({ queryKey: key, queryFn: notificationsApi.getPreferences });
  const update = useMutation({
    mutationFn: notificationsApi.updatePreferences,
    onMutate: (change) => {
      const before = queryClient.getQueryData<NotificationPreferences>(key);
      if (before) queryClient.setQueryData(key, { ...before, ...change });
      return before;
    },
    onSuccess: (saved) => queryClient.setQueryData(key, saved),
    onError: (failure, _change, before) => { queryClient.setQueryData(key, before); toast.error(extractApiError(failure)); },
  });
  return (
    <div className="page-content page-enter"><div className="container narrow">
      <PageHeader back="/notifications" title="Notification settings" subtitle="Updates about your bookings are always sent." />
      {isLoading ? <RowsLoading rows={2} /> : !data ? <ErrorState title="We could not load your settings" error={error} retry={() => void refetch()} />
        : (Object.keys(groups) as (keyof NotificationPreferences)[]).map((group) => (
          <section key={group} className="menu-group"><h2>{groups[group].title}</h2><p className="muted small" style={{ marginBottom: 10 }}>{groups[group].text}</p>
            <div className="menu-card">{(Object.keys(channels) as (keyof typeof channels)[]).map((channel) => (
              <label key={channel} className="menu-link"><span>{channels[channel]}</span>
                <span className="switch"><input type="checkbox" checked={data[group][channel]} disabled={update.isPending} onChange={(event) => update.mutate({ [group]: { ...data[group], [channel]: event.target.checked } })} /><span className="slider" /></span>
              </label>))}</div></section>))}
    </div></div>
  );
}
