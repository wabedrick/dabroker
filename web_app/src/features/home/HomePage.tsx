import React from 'react';
import { useQueries, useQuery } from '@tanstack/react-query';
import { Link, useNavigate } from 'react-router-dom';
import { ChevronRight, CreditCard, KeyRound, MapPin } from 'lucide-react';
import { auctionsApi } from '@/api/auctions';
import { bookingsApi } from '@/api/bookings';
import { lodgingsApi } from '@/api/lodgings';
import { propertiesApi } from '@/api/properties';
import { AuctionCard, LodgingCard, PropertyCard } from '@/components/listings/cards';
import { ErrorState } from '@/components/ui/States';
import { nextStep } from '@/lib/booking';
import { withFilters } from '@/lib/browseSearch';
import { useFeatures } from '@/lib/features';
import { useNow } from '@/lib/useNow';
import { formatDateTime } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';
import { StayFields } from '@/features/lodgings/LodgingListPage';

type Mode = 'sale' | 'rent' | 'stay';
const modes: Record<Mode, string> = { sale: 'Buy', rent: 'Rent', stay: 'Stay' };

function greeting(hour: number) {
  return hour < 12 ? 'Good morning' : hour < 17 ? 'Good afternoon' : 'Good evening';
}

export default function HomePage() {
  const user = useAuthStore((state) => state.user);
  const now = useNow(30_000);
  const featured = useQuery({ queryKey: ['home', 'featured'], queryFn: () => propertiesApi.promoted().then((r) => r.data.data), staleTime: 60_000 });
  const stays = useQuery({ queryKey: ['home', 'stays'], queryFn: () => lodgingsApi.list().then((r) => r.data.data) });
  const auctions = useQuery({ queryKey: ['home', 'auctions'], queryFn: () => auctionsApi.list({ status: 'live' }).then((r) => r.data.data), refetchInterval: 60_000 });
  const latest = useQuery({ queryKey: ['home', 'latest'], queryFn: () => propertiesApi.list({ per_page: 8 }).then((r) => r.data.data) });

  const rated = (stays.data ?? []).filter((lodging) => lodging.average_rating != null && lodging.ratings_count);
  rated.sort((a, b) => b.average_rating! - a.average_rating!);
  // A few rated stays do not fill the row, so the others follow them.
  const topRated = rated.length >= 6;
  const shownStays = (topRated ? rated : [...rated, ...(stays.data ?? []).filter((lodging) => !rated.includes(lodging))]).slice(0, 8);
  const firstName = user?.name.trim().split(/\s+/)[0];
  const failed = [stays, latest].every((query) => query.isError);

  return (
    <div className="page-enter">
      <section className="home-hero">
        <div className="container">
          <p className="greeting">{greeting(new Date(now).getHours())}{firstName && `, ${firstName}`}</p>
          <h1>Find your next place.</h1>
        </div>
      </section>
      <div className="container">
        <HomeSearch />
        {user && <NextStepCard now={now} />}

        {failed && <ErrorState title="We could not load the listings" error={latest.error} retry={() => { void latest.refetch(); void stays.refetch(); }} />}
        {!!featured.data?.length && <Row title="Featured properties" note="Promoted by their owners" three>{featured.data.map((item) => <PropertyCard key={item.id} property={item} />)}</Row>}
        {(stays.isLoading || shownStays.length > 0) && (
          <Row title={topRated ? 'Top-rated stays' : 'Places to stay'} to="/lodgings" loading={stays.isLoading}>
            {shownStays.map((item) => <LodgingCard key={item.id} lodging={item} />)}
          </Row>
        )}
        {(latest.isLoading || !!latest.data?.length) && (
          <Row title="Latest properties" to="/properties" loading={latest.isLoading}>{latest.data?.map((item) => <PropertyCard key={item.id} property={item} />)}</Row>
        )}
        {!!auctions.data?.length && (
          <Row title="Live auctions" to="/auctions">{auctions.data.slice(0, 8).map((item) => <AuctionCard key={item.public_id} auction={item} now={now} />)}</Row>
        )}
      </div>
    </div>
  );
}

function Row({ title, to, note, loading, three, children }: {
  title: string; to?: string; note?: string; loading?: boolean; three?: boolean; children: React.ReactNode;
}) {
  return (
    <section className="home-section home-row">
      <div className="home-section-title"><h2>{title}</h2>{to ? <Link to={to} aria-label={`See all: ${title}`}>See all</Link> : note && <span className="small muted">{note}</span>}</div>
      <div className={`shelf${three ? ' three' : ''}`}>
        {loading ? Array.from({ length: 4 }, (_, index) => <div key={index} className="skeleton" style={{ height: 210, borderRadius: 20 }} />) : children}
      </div>
    </section>
  );
}

function HomeSearch() {
  const navigate = useNavigate();
  const [mode, setMode] = React.useState<Mode>('sale');
  function submit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const fields = Object.fromEntries(new FormData(event.currentTarget)) as Record<string, string>;
    const query = withFilters(new URLSearchParams(), mode === 'stay' ? fields : { ...fields, category: mode });
    navigate(`${mode === 'stay' ? '/lodgings' : '/properties'}?${query}`);
  }
  return (
    <form className={`home-search${mode === 'stay' ? ' stay' : ''}`} role="search" onSubmit={submit}>
      <div className="segments" role="group" aria-label="What do you need?">
        {(Object.keys(modes) as Mode[]).map((key) => (
          <button key={key} type="button" aria-pressed={mode === key} onClick={() => setMode(key)}>{modes[key]}</button>
        ))}
      </div>
      <div className="search-fields">
        <div className="search-field wide">
          <MapPin size={22} aria-hidden="true" />
          <label><span className="hint">{{ sale: 'Homes, land and business space', rent: 'Homes and rooms by the month', stay: 'Hotels, lodges and guesthouses' }[mode]}</span>
            <input name="q" type="search" maxLength={100} placeholder="City or area" />
          </label>
        </div>
        {mode === 'stay' && <StayFields />}
        <button type="submit" className="btn btn-primary">Search</button>
      </div>
    </form>
  );
}

/** The one thing waiting for this guest: a payment before its deadline, or a check-in this week. */
function NextStepCard({ now }: { now: number }) {
  const { online_payments } = useFeatures();
  const list = useQuery({ queryKey: ['bookings', 'next'], queryFn: () => bookingsApi.list().then((r) => r.data.data) });
  // Payment deadlines are only sent with a single booking.
  const confirmed = online_payments ? (list.data ?? []).filter((booking) => booking.status === 'confirmed').slice(0, 5) : [];
  const details = useQueries({
    queries: confirmed.map(({ public_id }) => ({ queryKey: ['booking', public_id], queryFn: () => bookingsApi.show(public_id).then((r) => r.data.data) })),
  });
  const payments = new Map(details.flatMap(({ data }) => (data ? [[data.public_id, data.payment]] : [])));
  const step = nextStep((list.data ?? []).map((booking) => ({ ...booking, payment: payments.get(booking.public_id) })), new Date(now));
  if (!step) return null;
  const { booking, kind, days } = step;
  const place = booking.lodging?.title ?? 'Your booking';
  return (
    <Link className={`next-step${kind === 'pay' ? ' pay' : ''}`} to={`/bookings/${booking.public_id}`}>
      <span className="icon-disc">{kind === 'pay' ? <CreditCard size={22} /> : <KeyRound size={22} />}</span>
      <span className="record-main">
        <strong>{kind === 'pay' ? 'Pay to keep your booking' : `You check in ${days === 0 ? 'today' : days === 1 ? 'tomorrow' : `in ${days} days`}`}</strong>
        <span className="muted">{place}{kind === 'pay' ? `, pay by ${formatDateTime(booking.payment?.due_at)}` : booking.check_in_time ? `, from ${booking.check_in_time}` : ''}</span>
      </span>
      <ChevronRight size={20} aria-hidden="true" />
    </Link>
  );
}
