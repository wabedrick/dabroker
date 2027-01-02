import { useMutation, useQueryClient } from '@tanstack/react-query';
import { BedDouble, Edit, Hotel, Plus, Trash2 } from 'lucide-react';
import { Link } from 'react-router-dom';
import toast from 'react-hot-toast';
import { lodgingsApi } from '@/api/lodgings';
import OwnerRow from '@/components/listings/OwnerRow';
import LoadMore from '@/components/ui/LoadMore';
import PageHeader from '@/components/ui/PageHeader';
import { EmptyState, ErrorState, RowsLoading } from '@/components/ui/States';
import { useInfiniteList } from '@/lib/useInfiniteList';
import { extractApiError, formatPrice } from '@/lib/utils';
import type { Lodging } from '@/types';

export default function HostLodgingPage() {
  const queryClient = useQueryClient();
  const list = useInfiniteList<Lodging>(['host-lodgings'], (page) => lodgingsApi.hostList({ page }).then((r) => r.data));
  const refresh = () => { void queryClient.invalidateQueries({ queryKey: ['host-lodgings'] }); void queryClient.invalidateQueries({ queryKey: ['lodging'] }); };
  const failed = { onError: (error: unknown) => { toast.error(extractApiError(error)); }, onSettled: refresh };
  const remove = useMutation({ mutationFn: lodgingsApi.delete, onSuccess: () => toast.success('Lodging deleted.'), ...failed });
  const open = useMutation({ mutationFn: ({ id, available }: { id: string; available: boolean }) => lodgingsApi.saveHost(id, { is_available: available }), onSuccess: () => toast.success('Availability updated.'), ...failed });
  return (
    <div className="page-content page-enter"><div className="container medium">
      <PageHeader back="/owner" title="My lodgings"><Link className="btn btn-primary" to="/host/lodgings/new" id="new-lodging"><Plus size={18} /> List a place</Link></PageHeader>
      {list.isLoading ? <RowsLoading /> : list.isError && !list.items.length ? <ErrorState title="We could not load your lodgings" error={list.error} retry={() => void list.refetch()} />
        : list.items.length === 0 ? <EmptyState icon={Hotel} title="No lodgings yet" text="List your hotel, lodge or guesthouse to receive bookings."><Link className="btn btn-primary" to="/host/lodgings/new">List a place</Link></EmptyState>
          : <div className="stack">{list.items.map((lodging) => (
            <OwnerRow key={lodging.id} to={`/host/lodgings/${lodging.id}/edit`} title={lodging.title} media={lodging.media} kind="lodging" status={lodging.status} city={lodging.city} state={lodging.state} price={`${formatPrice(lodging.price_per_night, lodging.currency)} / night`}>
              <label className="row small" style={{ gap: 8 }}>Taking bookings<span className="switch"><input type="checkbox" aria-label={`${lodging.title} is taking bookings`} checked={lodging.is_available !== false} disabled={open.isPending} onChange={(event) => open.mutate({ id: lodging.id, available: event.target.checked })} /><span className="slider" /></span></label>
              <Link className="icon-btn" to={`/host/lodgings/${lodging.id}/rooms`} title="Rooms" aria-label={`Rooms of ${lodging.title}`}><BedDouble size={18} /></Link>
              <Link className="icon-btn" to={`/host/lodgings/${lodging.id}/edit`} title="Edit" aria-label={`Edit ${lodging.title}`}><Edit size={18} /></Link>
              <button type="button" className="icon-btn" style={{ color: 'var(--color-danger)' }} title="Delete" aria-label={`Delete ${lodging.title}`} disabled={remove.isPending} onClick={() => { if (confirm(`Delete ${lodging.title}?`)) remove.mutate(lodging.id); }}><Trash2 size={18} /></button>
            </OwnerRow>))}</div>}
      <LoadMore list={list} />
    </div></div>
  );
}
