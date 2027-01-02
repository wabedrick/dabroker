import { useQuery } from '@tanstack/react-query';
import { ClipboardList, Heart, Home, Hotel, MessageSquare, ShieldAlert, ShieldCheck, Wallet } from 'lucide-react';
import { Link } from 'react-router-dom';
import { ownerApi } from '@/api/owner';
import { MenuGroup, MenuLink } from '@/components/ui/Menu';
import PageHeader from '@/components/ui/PageHeader';
import { ErrorState, RowsLoading } from '@/components/ui/States';
import { formatTimeAgo } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';

const countLabels = { total: 'Properties', approved: 'Approved', pending: 'Waiting for review', rejected: 'Not approved' } as const;

export default function OwnerDashboardPage() {
  const isHost = useAuthStore((state) => state.isHost)();
  const { data, isLoading, error, refetch } = useQuery({ queryKey: ['owner-dashboard'], queryFn: ownerApi.dashboard });
  const verification = useQuery({ queryKey: ['owner-verification'], queryFn: ownerApi.verification });
  const identity = verification.data?.data.find((item) => item.kind === 'identity');
  const verified = verification.data?.owner_verified;
  const status = verified ? 'Your owner account is verified.'
    : identity?.status === 'pending' || identity?.status === 'under_review' ? 'Our staff are checking your documents.'
      : 'Send your identity documents once. Your listings are published after our staff approve them.';
  return (
    <div className="page-content page-enter"><div className="container medium">
      <PageHeader back="/profile" title="Owner dashboard" subtitle="Your business, at a glance" />
      {verification.data && <div className={`notice${verified ? ' success' : ' warning'}`} style={{ marginBottom: 20 }}>
        {verified ? <ShieldCheck size={22} /> : <ShieldAlert size={22} />}<div><strong>Owner verification</strong><p>{status}</p></div>
        {!verified && <Link className="btn btn-secondary btn-sm" to="/profile/verification">Review verification</Link>}</div>}
      {isLoading ? <RowsLoading rows={2} /> : !data ? <ErrorState title="We could not load your dashboard" error={error} retry={() => void refetch()} /> : <>
        <dl className="count-grid">{(Object.keys(countLabels) as (keyof typeof countLabels)[]).map((key) => <div key={key} className="card pad"><dt>{countLabels[key]}</dt><dd>{data.counts?.[key] ?? 0}</dd></div>)}</dl>
        <div className="menu-columns" style={{ marginTop: 28 }}>
          <MenuGroup title="Manage">
            <MenuLink icon={Home} label="My properties" to="/owner/properties" />
            {isHost && <MenuLink icon={Hotel} label="My lodgings" to="/host/lodgings" />}
            {isHost && <MenuLink icon={ClipboardList} label="Reservations" to="/host/bookings" />}
            <MenuLink icon={MessageSquare} label="Inquiries and messages" to="/inquiries" count={data.notifications?.unread_inquiries} />
            {isHost && <MenuLink icon={Wallet} label="Payout details" to="/owner/payout-account" />}
          </MenuGroup>
          <MenuGroup title="Who saved your properties">
            {data.recent_interested_buyers?.length ? data.recent_interested_buyers.slice(0, 5).map((item) => (
              <MenuLink key={item.id} icon={Heart} label={item.property?.title ?? 'Your property'} note={`${item.buyer?.name ?? 'Someone'}, ${formatTimeAgo(item.favorited_at)}`} to={item.property ? `/properties/${item.property.id}` : '/owner/properties'} />
            )) : <p className="muted" style={{ padding: 18 }}>Nobody yet. You see it here when someone saves one of your properties.</p>}
          </MenuGroup>
        </div>
      </>}
    </div></div>
  );
}
