import React from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Users } from 'lucide-react';
import { useParams } from 'react-router-dom';
import toast from 'react-hot-toast';
import { organizationsApi, type OrganizationMember } from '@/api/owner';
import Avatar from '@/components/ui/Avatar';
import LoadMore from '@/components/ui/LoadMore';
import PageHeader from '@/components/ui/PageHeader';
import { EmptyState, ErrorState, RowsLoading } from '@/components/ui/States';
import { useInfiniteList } from '@/lib/useInfiniteList';
import { extractApiError } from '@/lib/utils';

export default function OrganizationPage() {
  const { id = '' } = useParams();
  const queryClient = useQueryClient();
  const [number, setNumber] = React.useState('');
  const { data: name } = useQuery({ queryKey: ['organizations', 'name', id], queryFn: () => organizationsApi.list(1).then((page) => page.data.find((item) => item.id === id)?.legal_name ?? null) });
  const list = useInfiniteList<OrganizationMember>(['organization-members', id], (page) => organizationsApi.members(id, page));
  const settled = { onError: (error: unknown) => { toast.error(extractApiError(error)); }, onSettled: () => { void queryClient.invalidateQueries({ queryKey: ['organization-members', id] }); } };
  const invite = useMutation({ mutationFn: () => organizationsApi.invite(id, Number(number)), onSuccess: () => { toast.success('Invitation sent.'); setNumber(''); }, ...settled });
  const remove = useMutation({ mutationFn: (userId: number) => organizationsApi.removeMember(id, userId), onSuccess: () => toast.success('Removed.'), ...settled });
  return (
    <div className="page-content page-enter"><div className="container narrow stack">
      <PageHeader back="/organizations" title={name ?? 'Organization'} subtitle="People who may manage its listings" />
      {list.isLoading ? <RowsLoading rows={2} height={72} /> : list.isError ? <ErrorState title="We could not load the staff" error={list.error} retry={() => void list.refetch()} />
        : list.items.length === 0 ? <EmptyState icon={Users} title="No staff yet" text="Invite people who list property for this organization." />
          : list.items.map((member) => (
            <div key={member.user_id} className="record"><Avatar name={member.name} /><div className="record-main"><strong>{member.name}</strong><span className="small muted">{member.status === 'pending' ? 'Invited, not answered yet' : 'Staff'}</span></div>
              <button type="button" className="btn btn-ghost btn-sm" disabled={remove.isPending} onClick={() => { if (confirm(`Remove ${member.name}?`)) remove.mutate(member.user_id); }}>Remove</button></div>))}
      <LoadMore list={list} />
      <form className="card pad stack" onSubmit={(event) => { event.preventDefault(); invite.mutate(); }}>
        <h2 style={{ fontSize: '1.4rem' }}>Invite someone</h2>
        <p className="muted">Ask them for their DaBroker account number. They find it under Profile, Property-owning organizations.</p>
        <label className="form-label">Account number<input className="form-control" inputMode="numeric" pattern="[0-9]+" required value={number} onChange={(event) => setNumber(event.target.value)} /></label>
        <button type="submit" className="btn btn-primary" disabled={!/^\d+$/.test(number) || invite.isPending}>{invite.isPending ? 'Sending…' : 'Send invitation'}</button>
      </form>
    </div></div>
  );
}
