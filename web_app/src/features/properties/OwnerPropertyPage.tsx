import { useMutation, useQueryClient } from '@tanstack/react-query';
import { BedDouble, Edit, Gavel, Home, Megaphone, Plus, Trash2 } from 'lucide-react';
import { Link } from 'react-router-dom';
import toast from 'react-hot-toast';
import { propertiesApi } from '@/api/properties';
import OwnerRow from '@/components/listings/OwnerRow';
import LoadMore from '@/components/ui/LoadMore';
import PageHeader from '@/components/ui/PageHeader';
import { EmptyState, ErrorState, RowsLoading } from '@/components/ui/States';
import { useFeatures } from '@/lib/features';
import { useInfiniteList } from '@/lib/useInfiniteList';
import { extractApiError, formatPrice } from '@/lib/utils';
import type { Property } from '@/types';

export default function OwnerPropertyPage() {
  const queryClient = useQueryClient();
  const promotions = useFeatures().digital_purchases;
  const list = useInfiniteList<Property>(['owner-properties'], (page) => propertiesApi.ownerList({ page }).then((r) => r.data));
  const remove = useMutation({
    mutationFn: propertiesApi.delete,
    onSuccess: () => { toast.success('Property deleted.'); void queryClient.invalidateQueries({ queryKey: ['owner-properties'] }); },
    onError: (error) => toast.error(extractApiError(error)),
  });
  return (
    <div className="page-content page-enter"><div className="container medium">
      <PageHeader back="/owner" title="My properties"><Link className="btn btn-primary" to="/properties/new" id="new-property"><Plus size={18} /> List a property</Link></PageHeader>
      {list.isLoading ? <RowsLoading /> : list.isError && !list.items.length ? <ErrorState title="We could not load your properties" error={list.error} retry={() => void list.refetch()} />
        : list.items.length === 0 ? <EmptyState icon={Home} title="No properties yet" text="List your first property to reach buyers and renters."><Link className="btn btn-primary" to="/properties/new">List a property</Link></EmptyState>
          : <div className="stack">{list.items.map((property) => {
            const status = property.status ?? property.approval_status;
            const live = status === 'approved' && property.is_available;
            return (
              <OwnerRow key={property.id} to={`/properties/${property.id}`} title={property.title} media={property.gallery} kind="property" status={status} city={property.city} state={property.state}
                price={`${formatPrice(property.price, property.currency)}${property.category === 'rent' ? ' / month' : ''}`}>
                {live && promotions && <Link className="icon-btn" to={`/owner/properties/${property.id}/promote`} title="Promote" aria-label={`Promote ${property.title}`}><Megaphone size={18} /></Link>}
                {live && <Link className="icon-btn" to={`/owner/properties/${property.id}/auction`} title="Schedule auction" aria-label={`Schedule auction for ${property.title}`}><Gavel size={18} /></Link>}
                <Link className="icon-btn" to={`/owner/properties/${property.id}/rooms`} title="Rooms" aria-label={`Rooms of ${property.title}`}><BedDouble size={18} /></Link>
                <Link className="icon-btn" to={`/properties/${property.id}/edit`} title="Edit" aria-label={`Edit ${property.title}`}><Edit size={18} /></Link>
                <button type="button" className="icon-btn" style={{ color: 'var(--color-danger)' }} title="Delete" aria-label={`Delete ${property.title}`} disabled={remove.isPending} onClick={() => { if (confirm(`Delete ${property.title}?`)) remove.mutate(property.id); }}><Trash2 size={18} /></button>
              </OwnerRow>);
          })}</div>}
      <LoadMore list={list} />
    </div></div>
  );
}
