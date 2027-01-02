import React from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { Link, useNavigate, useParams } from 'react-router-dom';
import { CalendarCheck, CircleCheck, CircleX, Clock, MessageSquare, Star, type LucideIcon } from 'lucide-react';
import toast from 'react-hot-toast';
import { bookingsApi } from '@/api/bookings';
import { lodgingsApi } from '@/api/lodgings';
import ListingPhoto from '@/components/listings/ListingPhoto';
import Dialog from '@/components/safety/Dialog';
import { BackButton } from '@/components/ui/PageHeader';
import { ErrorState, RowsLoading } from '@/components/ui/States';
import { nightsBetween } from '@/lib/booking';
import { extractApiError, formatDate, formatDateTime, formatLocation, formatPrice } from '@/lib/utils';
import { useAuthStore } from '@/store/authStore';
import type { Booking, BookingStatus } from '@/types';
import { requestReason } from './bookingReason';
import { guestCount } from './BookingRow';
import HostDecision from './HostDecision';

const looks: Record<BookingStatus, { icon: LucideIcon; tone: string; guest: [string, string]; host: [string, string] }> = {
  pending: { icon: Clock, tone: 'warning', guest: ['Waiting for the host', 'Your request was sent. The host has not answered yet.'], host: ['Waiting for you', 'Approve or decline this request.'] },
  confirmed: { icon: CircleCheck, tone: 'success', guest: ['Booking confirmed', 'The host is expecting you.'], host: ['Booking confirmed', 'You approved this booking.'] },
  completed: { icon: CalendarCheck, tone: '', guest: ['Stay completed', 'How was it? You can write a review.'], host: ['Stay completed', 'This stay is over.'] },
  cancelled: { icon: CircleX, tone: 'danger', guest: ['Booking cancelled', 'This booking was cancelled.'], host: ['Booking cancelled', 'This booking was cancelled.'] },
  rejected: { icon: CircleX, tone: 'danger', guest: ['Booking declined', 'The host could not accept this request.'], host: ['Booking declined', 'You declined this request.'] },
};

export default function BookingDetailPage() {
  const { id = '' } = useParams();
  const navigate = useNavigate();
  const queryClient = useQueryClient();
  const user = useAuthStore((state) => state.user);
  const [reviewing, setReviewing] = React.useState(false);
  const { data: booking, isLoading, error, refetch } = useQuery({ queryKey: ['booking', id], queryFn: () => bookingsApi.show(id).then((r) => r.data.data) });
  const refresh = () => { for (const key of ['booking', 'bookings', 'host-bookings']) void queryClient.invalidateQueries({ queryKey: [key] }); };
  const cancel = useMutation({
    mutationFn: (reason?: string) => bookingsApi.cancel(id, reason),
    onSuccess: () => toast.success('Booking cancelled.'),
    onError: (failure) => toast.error(extractApiError(failure)),
    onSettled: refresh,
  });
  const chat = useMutation({
    mutationFn: () => bookingsApi.conversation(id),
    onSuccess: (conversation) => navigate(`/inquiries/${conversation}`),
    onError: (failure) => toast.error(extractApiError(failure)),
  });

  if (isLoading) return <div className="page-content"><div className="container narrow"><RowsLoading rows={3} height={160} /></div></div>;
  if (!booking) return <div className="page-content"><div className="container narrow"><ErrorState title="We could not open this booking" error={error} retry={() => void refetch()} /></div></div>;

  const guest = booking.user?.id === user?.id;
  const look = looks[booking.status] ?? looks.pending;
  const Icon = look.icon;
  const [title, text] = guest ? look.guest : look.host;
  const nights = nightsBetween(booking.check_in, booking.check_out);
  const active = booking.status === 'pending' || booking.status === 'confirmed';
  const money = (value: number | string) => `${booking.price_currency ?? ''} ${new Intl.NumberFormat('en-US', { maximumFractionDigits: 2 }).format(Number(value))}`.trim();

  return (
    <div className="page-content page-enter"><div className="container narrow stack">
      <div className="detail-tools" style={{ padding: 0, justifyContent: 'flex-start' }}><BackButton to={guest ? '/bookings' : '/host/bookings'} /><h1 style={{ fontSize: '1.75rem' }}>{guest ? 'Your booking' : 'Reservation'}</h1></div>
      <div className={`notice ${look.tone}`}><Icon size={24} aria-hidden="true" /><div><strong>{title}</strong><p>{text}</p>{booking.cancellation_reason && <p>Reason: {booking.cancellation_reason}</p>}</div></div>

      {booking.lodging && (
        <Link className="record" to={`/lodgings/${booking.lodging.id}`}>
          <span className="thumb"><ListingPhoto media={booking.lodging.media} kind="lodging" size={26} /></span>
          <span className="record-main"><strong className="record-title">{booking.lodging.title}</strong><span className="muted small">{formatLocation(booking.lodging.city, booking.lodging.state)}</span>
            {booking.lodging_room && <span className="muted small">{booking.lodging_room.name}</span>}</span>
        </Link>
      )}

      <PaymentSection booking={booking} onChanged={refresh} />

      <section className="card pad">
        <dl className="fact-grid">
          <div><dt>Check-in</dt><dd>{formatDate(booking.check_in)}</dd>{booking.check_in_time && <dd className="small muted">From {booking.check_in_time}</dd>}</div>
          <div><dt>Check-out</dt><dd>{formatDate(booking.check_out)}</dd></div>
          <div><dt>Staying</dt><dd>{nights} {nights === 1 ? 'night' : 'nights'}</dd></div>
          <div><dt>For</dt><dd>{guestCount(booking)}{(booking.rooms_count ?? 1) > 1 && `, ${booking.rooms_count} rooms`}</dd></div>
          {!guest && booking.user && <div><dt>Guest</dt><dd>{booking.user.name}</dd>{booking.user.email && <dd className="small"><a href={`mailto:${booking.user.email}`}>{booking.user.email}</a></dd>}</div>}
        </dl>
        {booking.total_price != null && <p className="row spread" style={{ borderTop: '1px solid var(--color-border)', marginTop: 20, paddingTop: 16 }}><span>Total</span><strong style={{ fontSize: '1.3rem' }}>{money(booking.total_price)}</strong></p>}
      </section>
      {booking.notes && <section className="card pad"><h2 style={{ fontSize: '1.2rem', marginBottom: 6 }}>{guest ? 'Your note' : 'Note from the guest'}</h2><p className="long-text">{booking.notes}</p></section>}

      <div className="row">
        {!guest && booking.status === 'pending' && <HostDecision booking={booking} />}
        {guest && booking.status === 'completed' && <button type="button" className="btn btn-primary" onClick={() => setReviewing(true)}><Star size={18} /> Write a review</button>}
        <button type="button" className="btn btn-secondary" disabled={chat.isPending} onClick={() => chat.mutate()}><MessageSquare size={18} /> Message {guest ? 'host' : 'guest'}</button>
        {active && (guest || booking.status === 'confirmed') && <button type="button" className="btn btn-ghost" style={{ color: 'var(--color-danger)' }} id="cancel-booking" disabled={cancel.isPending} onClick={() => {
          if (booking.status === 'confirmed') {
            const reason = requestReason('cancel', booking.payment?.cancel_note);
            if (reason) cancel.mutate(reason);
          } else if (confirm('Cancel this booking? This cannot be undone.')) cancel.mutate(undefined);
        }}>{cancel.isPending ? 'Cancelling…' : 'Cancel booking'}</button>}
      </div>
      <p className="small muted">Booking reference {booking.public_id}</p>
      {reviewing && booking.lodging && <ReviewDialog lodging={booking.lodging.id} title={booking.lodging.title} onClose={() => setReviewing(false)} />}
    </div></div>
  );
}

/** Money for this booking. Every rule and amount shown comes from the server. */
function PaymentSection({ booking, onChanged }: { booking: Booking; onChanged: () => void }) {
  const payment = booking.payment;
  const [problem, setProblem] = React.useState<string>();
  const options = { onSuccess: onChanged, onError: (error: unknown) => { toast.error(extractApiError(error)); } };
  const pay = useMutation({
    mutationFn: () => bookingsApi.pay(booking.public_id),
    onSuccess: (url) => { if (url) window.location.assign(url); else onChanged(); },
    onError: (error) => toast.error(extractApiError(error)),
  });
  const verify = useMutation({ mutationFn: () => bookingsApi.verifyPayment(booking.public_id), ...options });
  const arrive = useMutation({ mutationFn: () => bookingsApi.confirmArrival(booking.public_id), ...options });
  const report = useMutation({
    mutationFn: () => bookingsApi.reportProblem(booking.public_id, problem!.trim()),
    onSuccess: () => { toast.success('Our team will look into it.'); setProblem(undefined); onChanged(); },
  });
  if (!payment) return null;
  const { rules = [], message, cancel_note, can_pay, can_confirm_arrival, can_report_problem, needs_payout_details } = payment;
  if (!can_pay && !payment.paid_at && !message && !cancel_note && !rules.length && !can_confirm_arrival && !can_report_problem && !needs_payout_details) return null;
  return (
    <section className="card pad stack">
      <h2 style={{ fontSize: '1.4rem' }}>Payment</h2>
      {payment.test && <p className="notice warning">This is a practice payment. No real money moves.</p>}
      {can_pay && payment.due_at && <p><strong>Pay by {formatDateTime(payment.due_at)} to keep this booking.</strong></p>}
      {payment.paid_at && <p className="notice success">Paid on {formatDateTime(payment.paid_at)}.</p>}
      {message && <p>{message}</p>}
      {needs_payout_details && <p className="notice warning"><span>Tell us where to send your money. <Link to="/owner/payout-account">Add payout details</Link></span></p>}
      {rules.length > 0 && <ul className="plain-list">{rules.map((rule) => <li key={rule}>{rule}</li>)}</ul>}
      {cancel_note && <p className="muted">{cancel_note}</p>}
      {(can_pay || can_confirm_arrival || can_report_problem) && <div className="row">
        {can_pay && <>
          <button type="button" className="btn btn-primary" disabled={pay.isPending} onClick={() => pay.mutate()}>{pay.isPending ? 'Opening…' : `Pay ${formatPrice(booking.total_price, booking.price_currency)}`}</button>
          <button type="button" className="btn btn-ghost" disabled={verify.isPending} onClick={() => verify.mutate()}>{verify.isPending ? 'Checking…' : 'I have already paid'}</button>
        </>}
        {can_confirm_arrival && <button type="button" className="btn btn-primary" disabled={arrive.isPending} onClick={() => { if (confirm('Confirm that you have arrived?')) arrive.mutate(); }}>I have arrived</button>}
        {can_report_problem && <button type="button" className="btn btn-outline" onClick={() => setProblem('')}>Report a problem</button>}
      </div>}
      {problem !== undefined && (
        <Dialog title="Report a problem" busy={report.isPending} onClose={() => setProblem(undefined)}>
          <form className="stack" onSubmit={(event) => { event.preventDefault(); report.mutate(); }}>
            <p>Tell us what is wrong with your stay. The host's payout waits until our team has decided.</p>
            <label className="form-label">What happened?<textarea className="form-control" rows={5} minLength={10} maxLength={2000} required value={problem} onChange={(event) => setProblem(event.target.value)} /></label>
            {report.isError && <p role="alert" className="form-error">{extractApiError(report.error)}</p>}
            <button type="submit" className="btn btn-primary" disabled={problem.trim().length < 10 || report.isPending}>{report.isPending ? 'Sending…' : 'Send'}</button>
          </form>
        </Dialog>
      )}
    </section>
  );
}

function ReviewDialog({ lodging, title, onClose }: { lodging: string; title: string; onClose: () => void }) {
  const queryClient = useQueryClient();
  const [rating, setRating] = React.useState(0);
  const [review, setReview] = React.useState('');
  const send = useMutation({
    mutationFn: () => lodgingsApi.submitRating(lodging, rating, review),
    onSuccess: () => { toast.success('Thank you for your review.'); void queryClient.invalidateQueries({ queryKey: ['lodging', lodging] }); onClose(); },
  });
  return (
    <Dialog title={`Review ${title}`} busy={send.isPending} onClose={onClose}>
      <form className="stack" onSubmit={(event) => { event.preventDefault(); send.mutate(); }}>
        <fieldset className="row" style={{ border: 'none', gap: 2 }}>
          <legend className="form-label">How was your stay?</legend>
          {[1, 2, 3, 4, 5].map((stars) => (
            <button key={stars} type="button" className="icon-btn" aria-pressed={rating === stars} aria-label={`${stars} ${stars === 1 ? 'star' : 'stars'}`} onClick={() => setRating(stars)}>
              <Star size={28} color="var(--color-accent)" fill={stars <= rating ? 'var(--color-accent)' : 'none'} /></button>
          ))}
        </fieldset>
        <label className="form-label">Tell other guests about it (optional)<textarea className="form-control" rows={4} maxLength={1000} value={review} onChange={(event) => setReview(event.target.value)} /></label>
        {send.isError && <p role="alert" className="form-error">{extractApiError(send.error)}</p>}
        <button type="submit" className="btn btn-primary" disabled={!rating || send.isPending}>{send.isPending ? 'Sending…' : 'Send review'}</button>
      </form>
    </Dialog>
  );
}
