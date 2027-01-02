import React from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Ban } from 'lucide-react';
import Avatar from '@/components/ui/Avatar';
import PageHeader from '@/components/ui/PageHeader';
import { EmptyState, RowsLoading } from '@/components/ui/States';
import toast from 'react-hot-toast';
import { safetyApi } from '@/api/safety';
import { extractApiError } from '@/lib/utils';

export default function BlockedPeoplePage() {
  const [page, setPage] = React.useState(1);
  const client = useQueryClient();
  const people = useQuery({ queryKey: ['blocks', page], queryFn: () => safetyApi.blocks(page) });
  const unblock = useMutation({
    mutationFn: safetyApi.unblock,
    onSuccess: () => client.invalidateQueries(),
    onError: (error) => toast.error(extractApiError(error)),
  });
  return (
    <div className="page-content page-enter"><div className="container narrow">
      <PageHeader back="/profile" title="Blocked people" />
      {people.isPending && <RowsLoading rows={2} height={72} />}
      {people.isError && <button className="btn btn-secondary" onClick={() => void people.refetch()}>Could not load the list. Retry</button>}
      {people.data?.data.length === 0 && <EmptyState icon={Ban} title="You have not blocked anyone" text="You can block someone from their listing or conversation." />}
      {people.data?.data.map((person) => (
        <div key={person.user_id} className="record" style={{ marginTop: 12 }}>
          <Avatar name={person.name} /><strong className="record-main">{person.name}</strong>
          <button className="btn btn-secondary btn-sm" disabled={unblock.isPending} onClick={() => unblock.mutate(person.user_id)}>Unblock</button>
        </div>
      ))}
      {(people.data?.last_page ?? 1) > 1 && <div style={{ display: 'flex', gap: 12, marginTop: 16 }}>
        <button className="btn btn-ghost" disabled={page <= 1} onClick={() => setPage(page - 1)}>Previous</button>
        <button className="btn btn-ghost" disabled={page >= people.data!.last_page} onClick={() => setPage(page + 1)}>Next</button>
      </div>}
    </div></div>
  );
}
