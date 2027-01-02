import React from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Building2, ChevronRight } from 'lucide-react';
import { Link } from 'react-router-dom';
import toast from 'react-hot-toast';
import { organizationsApi } from '@/api/owner';
import LoadMore from '@/components/ui/LoadMore';
import PageHeader from '@/components/ui/PageHeader';
import { EmptyState, ErrorState, RowsLoading } from '@/components/ui/States';
import { useInfiniteList } from '@/lib/useInfiniteList';
import { extractApiError } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';
import type { Organization } from '@/types';

export default function OrganizationsPage() {
  const queryClient = useQueryClient();
  const me = useAuthStore((state) => state.user?.id);
  const [name, setName] = React.useState('');
  const list = useInfiniteList<Organization>(['organizations'], organizationsApi.list);
  const invitations = useQuery({ queryKey: ['organization-invitations'], queryFn: organizationsApi.invitations });
  const settled = {
    onError: (error: unknown) => { toast.error(extractApiError(error)); },
    onSettled: () => { void queryClient.invalidateQueries({ queryKey: ['organizations'] }); void queryClient.invalidateQueries({ queryKey: ['organization-invitations'] }); },
  };
  const create = useMutation({ mutationFn: () => organizationsApi.create(name.trim()), onSuccess: () => { toast.success('Organization added.'); setName(''); }, ...settled });
  const answer = useMutation({ mutationFn: ({ id, accept }: { id: string; accept: boolean }) => organizationsApi.answer(id, accept), ...settled });
  return (
    <div className="page-content page-enter"><div className="container narrow stack">
      <PageHeader back="/profile" title="Property-owning organizations" subtitle="For companies, churches, schools and others that own property" />
      {invitations.data?.map((item) => (
        <section key={item.id} className="notice"><Building2 size={22} /><div><strong>{item.legal_name}</strong><p>invites you to manage its listings.</p>
          <div className="row" style={{ marginTop: 10 }}>
            <button type="button" className="btn btn-primary btn-sm" disabled={answer.isPending} onClick={() => answer.mutate({ id: item.id, accept: true })}>Accept</button>
            <button type="button" className="btn btn-ghost btn-sm" disabled={answer.isPending} onClick={() => answer.mutate({ id: item.id, accept: false })}>Decline</button></div></div></section>))}
      {list.isLoading ? <RowsLoading rows={2} height={72} /> : list.isError ? <ErrorState title="We could not load your organizations" error={list.error} retry={() => void list.refetch()} />
        : list.items.length === 0 ? <EmptyState icon={Building2} title="No organizations" text="Add one below if you list property for an organization." />
          : list.items.map((item) => {
            const body = <><span className="icon-disc"><Building2 size={20} /></span><span className="record-main"><strong className="record-title">{item.legal_name}</strong>
              <span className="small muted">{item.is_representative ? 'You represent it' : 'You are staff'}{item.can_list ? '. You can list for it.' : '. Waiting for approval to list.'}</span></span></>;
            return item.is_representative ? <Link key={item.id} className="record" to={`/organizations/${item.id}`}>{body}<ChevronRight size={18} /></Link> : <div key={item.id} className="record">{body}</div>;
          })}
      <LoadMore list={list} />
      <p className="muted small">Your account number is <strong>{me}</strong>. Give it to an organization that wants to invite you.</p>
      <form className="card pad stack" onSubmit={(event) => { event.preventDefault(); create.mutate(); }}>
        <h2 style={{ fontSize: '1.4rem' }}>Add an organization</h2>
        <label className="form-label">Registered name<input className="form-control" required maxLength={255} value={name} onChange={(event) => setName(event.target.value)} /></label>
        <button type="submit" className="btn btn-primary" disabled={!name.trim() || create.isPending}>{create.isPending ? 'Adding…' : 'Add organization'}</button>
      </form>
    </div></div>
  );
}
