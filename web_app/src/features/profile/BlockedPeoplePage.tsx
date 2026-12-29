import React from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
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
    <div className="page-content container" style={{ maxWidth: 640 }}>
      <h1>Blocked people</h1>
      {people.isPending && <p>Loading…</p>}
      {people.isError && <button className="btn btn-secondary" onClick={() => void people.refetch()}>Could not load the list. Retry</button>}
      {people.data?.data.length === 0 && <p>You haven't blocked anyone. You can block someone from their listing or conversation.</p>}
      {people.data?.data.map((person) => (
        <div key={person.user_id} className="card" style={{ display: 'flex', alignItems: 'center', gap: 12, padding: 16, marginTop: 12 }}>
          <strong style={{ flex: 1 }}>{person.name}</strong>
          <button className="btn btn-secondary btn-sm" disabled={unblock.isPending} onClick={() => unblock.mutate(person.user_id)}>Unblock</button>
        </div>
      ))}
      {(people.data?.last_page ?? 1) > 1 && <div style={{ display: 'flex', gap: 12, marginTop: 16 }}>
        <button className="btn btn-ghost" disabled={page <= 1} onClick={() => setPage(page - 1)}>Previous</button>
        <button className="btn btn-ghost" disabled={page >= people.data!.last_page} onClick={() => setPage(page + 1)}>Next</button>
      </div>}
    </div>
  );
}
