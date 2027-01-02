import React from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Link, useNavigate, useParams, useSearchParams } from 'react-router-dom';
import { BedDouble, Clock, Edit, MapPin, Minus, Plus, Star, Users } from 'lucide-react';
import toast from 'react-hot-toast';
import { bookingsApi } from '@/api/bookings';
import { lodgingsApi } from '@/api/lodgings';
import { CheckBadges, DetailTools, LongText, PersonCard, ShareButton } from '@/components/listings/detail';
import Gallery from '@/components/listings/Gallery';
import { RoomCard } from '@/components/listings/RoomCard';
import SaveButton from '@/components/listings/SaveButton';
import Dialog from '@/components/safety/Dialog';
import ReportButton from '@/components/safety/ReportButton';
import PropertyMap from '@/components/shared/PropertyMap';
import Avatar from '@/components/ui/Avatar';
import { ErrorState } from '@/components/ui/States';
import { bookingRequest, localDate, nightsBetween } from '@/lib/booking';
import { useFeatures } from '@/lib/features';
import { validMapCoordinates } from '@/lib/mapCoordinates';
import { useRequireSignIn } from '@/lib/session';
import { extractApiError, formatDate, formatLocation, formatPrice, getLodgingTypeLabel } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';
import type { Lodging, LodgingRoom } from '@/types';
import { DetailLoading } from '@/features/properties/PropertyDetailPage';
import { amenityIcon } from './lodgingOptions';

export default function LodgingDetailPage() {
  const { id = '' } = useParams();
  const user = useAuthStore((state) => state.user);
  const { data: lodging, isLoading, error, refetch } = useQuery({
    queryKey: ['lodging', id],
    queryFn: () => lodgingsApi.show(id),
  });
  if (isLoading) return <DetailLoading />;
  if (!lodging) return <div className="page-content"><div className="container"><ErrorState title="We could not open this place" error={error} retry={() => void refetch()} /></div></div>;
  return <LodgingDetail key={lodging.id} lodging={lodging} mine={!!user && lodging.host?.id === user.id} me={user?.id} />;
}

function LodgingDetail({ lodging, mine, me }: { lodging: Lodging; mine: boolean; me?: number }) {
  const [search] = useSearchParams();
  const today = localDate(new Date());
  const [from, to] = [search.get('from') ?? '', search.get('to') ?? ''];
  const valid = from >= today && nightsBetween(from, to) > 0;
  const [room, setRoom] = React.useState<LodgingRoom>();
  const [stay, setStay] = React.useState({ checkIn: valid ? from : '', checkOut: valid ? to : '', guests: Math.max(1, Math.floor(Number(search.get('guests')) || 1)), rooms: 1 });
  const [booking, setBooking] = React.useState(false);
  const rooms = lodging.rooms ?? [];
  const price = <>{formatPrice(room?.price ?? lodging.price_per_night, room?.currency ?? lodging.currency)}<small> / night</small></>;
  const form = <BookingForm lodging={lodging} room={room} stay={stay} onStay={setStay} />;

  return (
    <div className="page-content page-enter">
      <div className="container">
        <DetailTools back="/lodgings">
          <ShareButton title={lodging.title} />
          {!mine && <SaveButton kind="lodging" id={lodging.id} title={lodging.title} saved={lodging.is_favorited} className="icon-btn" />}
          {!mine && <ReportButton type="lodging" id={lodging.id} iconOnly />}
        </DetailTools>
        <Gallery media={lodging.media ?? []} title={lodging.title} kind="lodging" canReport={!mine} />

        <div className="detail-layout">
          <div>
            <div className="row" style={{ gap: 8, marginBottom: 12 }}>
              <span className="badge badge-primary">{getLodgingTypeLabel(lodging.type)}</span>
              {lodging.host?.is_superhost && <span className="badge badge-success">Superhost</span>}
              {lodging.is_available === false && <span className="badge badge-warning">Not taking bookings now</span>}
              <CheckBadges checks={lodging.identity_checks} ownershipReviewed={lodging.ownership_evidence_reviewed} />
            </div>
            <h1 className="detail-title">{lodging.title}</h1>
            <p className="row muted" style={{ gap: 6, marginTop: 10 }}><MapPin size={18} aria-hidden="true" />{[lodging.address, formatLocation(lodging.city, lodging.state)].filter(Boolean).join(', ')}</p>
            <div className="listing-card-facts" style={{ marginTop: 12, fontSize: '1rem' }}>
              {lodging.average_rating != null && !!lodging.ratings_count && <span><Star size={17} fill="var(--color-accent)" color="var(--color-accent)" aria-hidden="true" /> {lodging.average_rating.toFixed(1)} ({lodging.ratings_count} {lodging.ratings_count === 1 ? 'review' : 'reviews'})</span>}
              {lodging.max_guests != null && <span><Users size={17} aria-hidden="true" /> Up to {lodging.max_guests} guests</span>}
              {lodging.total_rooms != null && <span><BedDouble size={17} aria-hidden="true" /> {lodging.total_rooms} {lodging.total_rooms === 1 ? 'room' : 'rooms'}</span>}
              {lodging.check_in_time && <span><Clock size={17} aria-hidden="true" /> Check-in from {lodging.check_in_time}</span>}
            </div>

            {lodging.description && <section className="detail-section"><h2>About this place</h2><LongText text={lodging.description} /></section>}
            {rooms.length > 0 && <section className="detail-section"><h2>Choose a room</h2>
              <div className="stack">{rooms.map((item) => <RoomCard key={item.id} room={item} kind="lodging" per=" / night" chosen={room?.id === item.id}
                onChoose={mine ? undefined : () => setRoom(room?.id === item.id ? undefined : item)} />)}</div></section>}
            {!!lodging.amenities?.length && <section className="detail-section"><h2>What this place offers</h2>
              <ul className="tick-list">{lodging.amenities.map((name) => { const Icon = amenityIcon(name); return <li key={name}><Icon size={20} aria-hidden="true" />{name}</li>; })}</ul></section>}
            {!!lodging.rules?.length && <section className="detail-section"><h2>House rules</h2><ul className="plain-list">{lodging.rules.map((rule) => <li key={rule}>{rule}</li>)}</ul></section>}
            <Reviews lodging={lodging} me={me} />
            {lodging.host && <section className="detail-section"><h2>Your host</h2>
              <PersonCard person={lodging.host} role={lodging.host.is_superhost ? 'Superhost' : 'Host'} mine={mine} />
              {!mine && <p className="small muted" style={{ marginTop: 12 }}>You can write to the host as soon as you have requested a booking.</p>}</section>}
            {validMapCoordinates(lodging.latitude, lodging.longitude) && <section className="detail-section"><h2>Where you will be</h2><PropertyMap lat={lodging.latitude!} lng={lodging.longitude!} title={lodging.title} /></section>}
          </div>

          <aside className="detail-side as-bar">
            <div className="side-card stack">
              <p className="detail-price">{price}</p>
              {mine ? <Link className="btn btn-primary" to={`/host/lodgings/${lodging.id}/edit`}><Edit size={18} /> Edit listing</Link> : form}
            </div>
          </aside>
        </div>
        <div className="action-bar">
          <div>{price}<small>{room?.name ?? lodging.title}</small></div>
          {mine ? <Link className="btn btn-primary" to={`/host/lodgings/${lodging.id}/edit`}><Edit size={18} /> Edit</Link>
            : <button type="button" className="btn btn-primary" onClick={() => setBooking(true)}>Choose dates</button>}
        </div>
      </div>
      {booking && <Dialog title={room?.name ?? lodging.title} onClose={() => setBooking(false)}>{form}</Dialog>}
    </div>
  );
}

interface Stay { checkIn: string; checkOut: string; guests: number; rooms: number }

/** Dates, guests and the price. The server has the last word on the price and the free rooms. */
function BookingForm({ lodging, room, stay, onStay }: { lodging: Lodging; room?: LodgingRoom; stay: Stay; onStay: (stay: Stay) => void }) {
  const navigate = useNavigate();
  const queryClient = useQueryClient();
  const requireSignIn = useRequireSignIn();
  const { online_payments } = useFeatures();
  const [notes, setNotes] = React.useState('');
  const { checkIn, checkOut, guests, rooms } = stay;
  const nights = nightsBetween(checkIn, checkOut);
  const today = localDate(new Date());
  const check = useQuery({
    queryKey: ['lodging', lodging.id, 'free', checkIn, checkOut, room?.id],
    queryFn: () => lodgingsApi.availability(lodging.id, checkIn, checkOut, room?.id),
    enabled: nights > 0, staleTime: 30_000,
  });
  const free = check.data?.available_rooms;
  const price = Number(room?.price ?? lodging.price_per_night ?? 0);
  const currency = room?.currency ?? lodging.currency;
  const mostGuests = ((room ? room.capacity : lodging.max_guests) ?? 50) * rooms;
  const book = useMutation({
    mutationFn: () => bookingsApi.create(bookingRequest({ lodgingId: lodging.id, roomId: room?.id, checkIn, checkOut, guests, rooms, notes })),
    onSuccess: (created) => {
      toast.success('Booking request sent.');
      void queryClient.invalidateQueries({ queryKey: ['bookings'] });
      navigate(`/bookings/${created.public_id}`);
    },
  });
  const full = free !== undefined && free < rooms;
  const blocked = lodging.is_available === false;

  function dayAfter(date: string) {
    const next = new Date(`${date}T12:00:00`);
    next.setDate(next.getDate() + 1);
    return localDate(next);
  }

  return (
    <form className="stack" onSubmit={(event) => { event.preventDefault(); requireSignIn(() => book.mutate()); }}>
      {blocked && <p className="notice warning">This place is not taking bookings now.</p>}
      {room && <p className="small">Room: <strong>{room.name}</strong></p>}
      <div className="date-pair">
        <label>Check-in<input type="date" required min={today} value={checkIn} onChange={({ target }) => onStay({
          ...stay, checkIn: target.value, checkOut: target.value && (!checkOut || checkOut <= target.value) ? dayAfter(target.value) : checkOut,
        })} /></label>
        <label>Check-out<input type="date" required min={checkIn ? dayAfter(checkIn) : today} value={checkOut} onChange={({ target }) => onStay({ ...stay, checkOut: target.value })} /></label>
      </div>
      <div>
        <Stepper label="Guests" value={guests} max={mostGuests} onChange={(value) => onStay({ ...stay, guests: value })} />
        <Stepper label="Rooms" value={rooms} max={Math.max(1, free ?? room?.quantity ?? lodging.total_rooms ?? 1)} onChange={(value) => onStay({ ...stay, rooms: value })} />
      </div>
      <label className="form-label">Message to the host (optional)<textarea className="form-control" rows={2} maxLength={1000} value={notes} onChange={(event) => setNotes(event.target.value)} /></label>
      {nights > 0 && <div role="status">
        {check.isFetching ? <p className="small muted">Checking these dates…</p>
          : check.isError ? <p className="form-error">{extractApiError(check.error)}</p>
            : full ? <p className="notice danger">{free === 0 ? 'No rooms are free on these dates.' : `Only ${free} ${free === 1 ? 'room is' : 'rooms are'} free on these dates.`}</p>
              : free !== undefined && <p className="small" style={{ color: 'var(--color-success)' }}>Free on these dates</p>}
      </div>}
      {nights > 0 && price > 0 && <dl className="detail-rows">
        <div><dt>{formatPrice(price, currency)} × {nights} {nights === 1 ? 'night' : 'nights'}{rooms > 1 && ` × ${rooms} rooms`}</dt><dd style={{ textAlign: 'right', fontWeight: 700 }}>{formatPrice(price * nights * rooms, currency)}</dd></div>
      </dl>}
      {book.isError && <p role="alert" className="form-error">{extractApiError(book.error)}</p>}
      <button type="submit" className="btn btn-primary btn-lg" id="book-now" disabled={blocked || nights < 1 || full || book.isPending}>{book.isPending ? 'Sending request…' : 'Request to book'}</button>
      <p className="small muted">{online_payments ? 'You pay nothing now. The host answers first, then you pay to keep the booking.' : 'You pay nothing here. The host answers your request first.'}</p>
    </form>
  );
}

function Stepper({ label, value, max, onChange }: { label: string; value: number; max: number; onChange: (value: number) => void }) {
  return (
    <div className="stepper" role="group" aria-label={label}>
      <span>{label}</span>
      <button type="button" aria-label={`Fewer ${label.toLowerCase()}`} disabled={value <= 1} onClick={() => onChange(value - 1)}><Minus size={17} /></button>
      <output aria-live="polite">{value}</output>
      <button type="button" aria-label={`More ${label.toLowerCase()}`} disabled={value >= max} onClick={() => onChange(value + 1)}><Plus size={17} /></button>
    </div>
  );
}

export function Stars({ rating }: { rating: number }) {
  return <span role="img" aria-label={`${rating} out of 5 stars`} style={{ display: 'inline-flex', gap: 2 }}>
    {Array.from({ length: 5 }, (_, index) => <Star key={index} size={15} color="var(--color-accent)" fill={index < rating ? 'var(--color-accent)' : 'none'} aria-hidden="true" />)}
  </span>;
}

function Reviews({ lodging, me }: { lodging: Lodging; me?: number }) {
  const count = lodging.ratings_count ?? 0;
  const reviews = useQuery({ queryKey: ['lodging', lodging.id, 'reviews'], queryFn: () => lodgingsApi.ratings(lodging.id).then((r) => r.data.data), enabled: count > 0 });
  return (
    <section className="detail-section">
      <h2>{count ? `${lodging.average_rating?.toFixed(1)} from ${count} ${count === 1 ? 'review' : 'reviews'}` : 'Reviews'}</h2>
      {!count && <p className="muted">No reviews yet. Guests can write one after their stay.</p>}
      {reviews.isError && <button type="button" className="btn btn-secondary btn-sm" onClick={() => void reviews.refetch()}>Could not load reviews. Try again</button>}
      <div className="review-cards-grid">{reviews.data?.map((review) => (
        <article key={review.id} className="stack-sm">
          <div className="person"><Avatar name={review.user?.name ?? 'Guest'} src={review.user?.avatar} />
            <div><strong>{review.user?.name ?? 'Guest'}</strong><p className="small muted">{formatDate(review.created_at)}</p></div>
            {review.user?.id !== me && <ReportButton type="review" id={review.id} iconOnly />}</div>
          <Stars rating={review.rating} />
          {review.review && <p>{review.review}</p>}
        </article>))}</div>
    </section>
  );
}
