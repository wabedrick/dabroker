import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Bell, CalendarDays, Flag, Gavel, Heart, Home, Hotel, MessageSquare, Settings, ShieldCheck, Users, type LucideIcon } from 'lucide-react';
import { Link, useNavigate } from 'react-router-dom';
import { notificationsApi } from '@/api/inquiries';
import { propertiesApi } from '@/api/properties';
import LoadMore from '@/components/ui/LoadMore';
import PageHeader from '@/components/ui/PageHeader';
import { EmptyState, ErrorState, RowsLoading } from '@/components/ui/States';
import { notificationPath } from '@/lib/notificationTarget';
import { useInfiniteList } from '@/lib/useInfiniteList';
import { formatTimeAgo } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';
import type { AppNotification } from '@/types';

const icons: Record<string, LucideIcon> = {
  booking: CalendarDays, inquiry: MessageSquare, property: Home, lodging: Hotel, auction: Gavel, organization: Users, report: Flag,
  verification: ShieldCheck, verification_review: ShieldCheck, property_review: Home, lodging_review: Hotel,
};

export default function NotificationListPage() {
  const navigate = useNavigate();
  const queryClient = useQueryClient();
  const isOwner = useAuthStore((state) => state.isOwner)();
  const list = useInfiniteList<AppNotification>(['notifications'], notificationsApi.list, { refetchInterval: 60_000 });
  const refresh = () => { void queryClient.invalidateQueries({ queryKey: ['notifications'] }); void queryClient.invalidateQueries({ queryKey: ['notif-counters'] }); };
  const read = useMutation({ mutationFn: notificationsApi.read, onSettled: refresh });
  const readAll = useMutation({ mutationFn: notificationsApi.readAll, onSettled: refresh });

  function open(item: AppNotification) {
    if (!item.read_at) read.mutate(item.id);
    const path = notificationPath(item.target);
    if (path) navigate(path);
  }

  return (
    <div className="page-content page-enter"><div className="container narrow">
      <PageHeader title="Notifications">
        {list.items.some((item) => !item.read_at) && <button type="button" className="btn btn-ghost btn-sm" disabled={readAll.isPending} onClick={() => readAll.mutate()}>Mark all as read</button>}
        <Link to="/notifications/preferences" className="icon-btn" aria-label="Notification settings" title="Settings"><Settings size={20} /></Link>
      </PageHeader>
      {isOwner && <InterestedBuyers />}
      {list.isLoading ? <RowsLoading height={84} />
        : list.isError && list.items.length === 0 ? <ErrorState title="We could not load your notifications" error={list.error} retry={() => void list.refetch()} />
          : list.items.length === 0 ? <EmptyState icon={Bell} title="You are up to date" text="Messages, bookings and answers about your listings appear here." />
            : <div className="stack-sm">{list.items.map((item) => {
              const Icon = icons[item.target?.kind ?? ''] ?? Bell;
              return (
                <button key={item.id} type="button" className={`record${item.read_at ? '' : ' unread'}`} style={{ flexWrap: 'nowrap', textAlign: 'left', width: '100%' }} onClick={() => open(item)}>
                  <span className="icon-disc"><Icon size={20} /></span>
                  <span className="record-main"><strong>{item.title}</strong><span className="small">{item.body}</span><span className="small muted">{formatTimeAgo(item.created_at)}{!item.read_at && <span className="sr-only">, unread</span>}</span></span>
                </button>
              );
            })}</div>}
      <LoadMore list={list} />
    </div></div>
  );
}

/** People who saved one of this owner's properties since they last looked. */
function InterestedBuyers() {
  const queryClient = useQueryClient();
  const { data = [] } = useQuery({ queryKey: ['interested-buyers'], queryFn: () => propertiesApi.interestedBuyers().then((r) => r.data.data) });
  const seen = useMutation({
    mutationFn: notificationsApi.acknowledgeFavorites,
    onSettled: () => { for (const key of ['interested-buyers', 'notif-counters', 'owner-dashboard']) void queryClient.invalidateQueries({ queryKey: [key] }); },
  });
  if (!data.length) return null;
  const fresh = data.filter((item) => !item.owner_read_at);
  return (
    <section className="card pad" style={{ marginBottom: 20 }}>
      <div className="row spread"><h2 style={{ fontSize: '1.3rem' }}>Who saved your properties</h2>
        {fresh.length > 0 && <button type="button" className="btn btn-ghost btn-sm" disabled={seen.isPending} onClick={() => seen.mutate()}>Mark as seen</button>}</div>
      <ul className="plain-rows">{(fresh.length ? fresh : data).slice(0, 5).map((item) => (
        <li key={item.id}><Heart size={17} aria-hidden="true" /><span><strong>{item.buyer?.name ?? 'Someone'}</strong> saved {item.property ? <Link to={`/properties/${item.property.id}`}>{item.property.title}</Link> : 'your property'}</span><span className="small muted">{formatTimeAgo(item.favorited_at)}</span></li>))}</ul>
    </section>
  );
}
