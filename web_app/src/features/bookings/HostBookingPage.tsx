import React from 'react';
import { ClipboardList } from 'lucide-react';
import { bookingsApi } from '@/api/bookings';
import LoadMore from '@/components/ui/LoadMore';
import PageHeader from '@/components/ui/PageHeader';
import { EmptyState, ErrorState, RowsLoading } from '@/components/ui/States';
import { useInfiniteList } from '@/lib/useInfiniteList';
import type { Booking, BookingStatus } from '@/types';
import BookingRow from './BookingRow';
import HostDecision from './HostDecision';

const tabs: Partial<Record<BookingStatus | 'all', string>> = { all: 'All', pending: 'Waiting for you', confirmed: 'Confirmed', completed: 'Completed', rejected: 'Declined', cancelled: 'Cancelled' };

export default function HostBookingPage() {
  const [tab, setTab] = React.useState<BookingStatus | 'all'>('all');
  const list = useInfiniteList<Booking>(['host-bookings'], (page) => bookingsApi.hostList({ page }).then((r) => r.data));
  const shown = list.items.filter((booking) => tab === 'all' || booking.status === tab);
  return (
    <div className="page-content page-enter"><div className="container narrow">
      <PageHeader back="/owner" title="Guest reservations" subtitle="Requests and stays at your lodgings" />
      <div className="chip-row" style={{ marginBottom: 20 }}>
        {(Object.keys(tabs) as (BookingStatus | 'all')[]).map((key) => <button key={key} type="button" className={`chip${tab === key ? ' active' : ''}`} aria-pressed={tab === key} onClick={() => setTab(key)}>{tabs[key]}</button>)}
      </div>
      {list.isLoading ? <RowsLoading />
        : list.isError && list.items.length === 0 ? <ErrorState title="We could not load reservations" error={list.error} retry={() => void list.refetch()} />
          : shown.length === 0 && !list.hasNextPage ? <EmptyState icon={ClipboardList} title="No reservations here" text="Booking requests from guests appear on this page." />
            : <div className="stack">{shown.map((booking) => <BookingRow key={booking.public_id} booking={booking} title={booking.user?.name ?? 'Guest'}>
              {booking.status === 'pending' && <HostDecision booking={booking} />}</BookingRow>)}</div>}
      <LoadMore list={list} />
    </div></div>
  );
}
