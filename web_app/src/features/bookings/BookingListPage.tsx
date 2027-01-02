import React from 'react';
import { CalendarDays } from 'lucide-react';
import { Link } from 'react-router-dom';
import { bookingsApi } from '@/api/bookings';
import LoadMore from '@/components/ui/LoadMore';
import PageHeader from '@/components/ui/PageHeader';
import { EmptyState, ErrorState, RowsLoading } from '@/components/ui/States';
import { localDate, tripFilter, type TripFilter } from '@/lib/booking';
import { useInfiniteList } from '@/lib/useInfiniteList';
import type { Booking } from '@/types';
import BookingRow from './BookingRow';

const tabs: Record<TripFilter, string> = { upcoming: 'Upcoming', past: 'Past', cancelled: 'Cancelled' };

export default function BookingListPage() {
  const [tab, setTab] = React.useState<TripFilter>('upcoming');
  const list = useInfiniteList<Booking>(['bookings'], (page) => bookingsApi.list({ page }).then((r) => r.data));
  const shown = list.items.filter((booking) => tripFilter(booking, localDate(new Date())) === tab);
  return (
    <div className="page-content page-enter"><div className="container narrow">
      <PageHeader title="My bookings" />
      <div className="segments" role="group" aria-label="Which bookings" style={{ marginBottom: 20 }}>
        {(Object.keys(tabs) as TripFilter[]).map((key) => <button key={key} type="button" aria-pressed={tab === key} onClick={() => setTab(key)}>{tabs[key]}</button>)}
      </div>
      {list.isLoading ? <RowsLoading />
        : list.isError && list.items.length === 0 ? <ErrorState title="We could not load your bookings" error={list.error} retry={() => void list.refetch()} />
          : shown.length === 0 && !list.hasNextPage ? (
            <EmptyState icon={CalendarDays} title={{ upcoming: 'No stays planned', past: 'No past stays', cancelled: 'No cancelled bookings' }[tab]} text={tab === 'upcoming' ? 'When you book a place to stay, it appears here.' : undefined}>
              {tab === 'upcoming' && <Link className="btn btn-primary" to="/lodgings">Find a place to stay</Link>}
            </EmptyState>
          ) : <div className="stack">{shown.map((booking) => <BookingRow key={booking.public_id} booking={booking} />)}</div>}
      <LoadMore list={list} />
    </div></div>
  );
}
