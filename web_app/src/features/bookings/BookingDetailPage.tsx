import { requestReason } from '@/features/bookings/bookingReason';
import { useParams, useNavigate } from 'react-router-dom';
import { useQuery, useMutation } from '@tanstack/react-query';
import { ArrowLeft, CheckCircle, Clock, XCircle, Star, MessageCircle, MapPin } from 'lucide-react';
import { bookingsApi } from '@/api/bookings';
import { formatDate, formatPrice, getBookingStatusColor } from '@/lib/utils';

// ─── Status helpers ───────────────────────────────────────────────
const STATUS_CONFIG: Record<string, { icon: string; label: string; sub: string; cls: string }> = {
  confirmed: { icon: '✅', label: 'Booking confirmed!', sub: 'Your reservation is confirmed. Get ready for your stay.', cls: 'confirmed' },
  pending:   { icon: '⏳', label: 'Pending approval', sub: "Your request has been sent. The host will respond within 24 hours.", cls: 'pending' },
  cancelled: { icon: '❌', label: 'Booking cancelled', sub: 'This booking has been cancelled.', cls: 'cancelled' },
  completed: { icon: '🏁', label: 'Stay completed', sub: 'We hope you had a great time! Leave a review for your host.', cls: 'completed' },
  rejected:  { icon: '❌', label: 'Booking declined', sub: 'The host was unable to accept this request.', cls: 'cancelled' },
};

// ─── Timeline helper ──────────────────────────────────────────────
const TIMELINE_STEPS = [
  { key: 'requested', label: 'Requested' },
  { key: 'confirmed', label: 'Confirmed' },
  { key: 'check_in',  label: 'Check-in' },
  { key: 'check_out', label: 'Check-out' },
  { key: 'completed', label: 'Completed' },
];

function getTimelineState(status: string, step: string) {
  const order = ['requested', 'confirmed', 'check_in', 'check_out', 'completed'];
  const statusToStep: Record<string, string> = {
    pending: 'requested',
    confirmed: 'confirmed',
    cancelled: 'requested',
    rejected: 'requested',
    completed: 'completed',
  };
  const currentStep = statusToStep[status] ?? 'requested';
  const currentIdx = order.indexOf(currentStep);
  const stepIdx = order.indexOf(step);
  if (status === 'cancelled' || status === 'rejected') return 'none';
  if (stepIdx < currentIdx) return 'done';
  if (stepIdx === currentIdx) return 'current';
  return 'none';
}

export default function BookingDetailPage() {
  const { id } = useParams<{ id: string }>();
  const navigate = useNavigate();

  const { data: booking, isLoading } = useQuery({
    queryKey: ['booking', id],
    queryFn: () => bookingsApi.show(id!).then(r => r.data.data),
    enabled: !!id,
  });

  const { mutate: cancel, isPending: isCancelling } = useMutation({
    mutationFn: (reason?: string) => bookingsApi.cancel(id!, reason).then(r => r.data),
    onSuccess: () => navigate('/bookings'),
  });

  if (isLoading) {
    return (
      <div className="page-content"><div className="container">
        <div className="skeleton" style={{ height: 500, borderRadius: 'var(--radius-xl)', maxWidth: 680, margin: '0 auto' }} />
      </div></div>
    );
  }

  if (!booking) {
    return (
      <div className="page-content"><div className="container"><div className="empty-state">
        <h3>Booking not found</h3>
        <button className="btn btn-primary" onClick={() => navigate('/bookings')}>Back to bookings</button>
      </div></div></div>
    );
  }

  const nights = booking.nights ?? 0;
  const status = booking.status ?? 'pending';
  const statusCfg = STATUS_CONFIG[status] ?? STATUS_CONFIG.pending;
  const thumb = booking.lodging?.media?.[0]?.thumb_url ?? booking.lodging?.media?.[0]?.url;

  const subtotal = booking.total_price ?? 0;
  const serviceFee = Math.round(subtotal * (1/11)); // reverse from 10% added
  const nightlyTotal = subtotal - serviceFee;

  return (
    <div className="page-content page-enter">
      <div className="container">
        <button className="btn btn-ghost btn-sm" style={{ marginBottom: 20 }} onClick={() => navigate(-1)}>
          <ArrowLeft size={16} /> Back
        </button>

        <div className="booking-receipt">
          {/* Status banner */}
          <div className={`booking-status-banner ${statusCfg.cls}`}>
            <div className="booking-status-banner-icon">{statusCfg.icon}</div>
            <div className="booking-status-banner-text">
              <strong>{statusCfg.label}</strong>
              <span>{statusCfg.sub}</span>
              {booking.cancellation_reason && <p>Reason: {booking.cancellation_reason}</p>}
            </div>
          </div>

          <div className="card" style={{ borderRadius: '0 0 var(--radius-xl) var(--radius-xl)', borderTop: 'none', overflow: 'hidden' }}>
            {/* Booking timeline */}
            {status !== 'cancelled' && status !== 'rejected' && (
              <div className="booking-timeline">
                {TIMELINE_STEPS.map((step, i) => {
                  const state = getTimelineState(status, step.key);
                  return (
                    <div key={step.key} style={{ display: 'flex', alignItems: 'center', flex: i < TIMELINE_STEPS.length - 1 ? '1' : 'none' }}>
                      <div className={`timeline-step${state !== 'none' ? ` ${state}` : ''}`}>
                        <div className="timeline-step-dot">
                          {state === 'done' ? '✓' : i + 1}
                        </div>
                        <div className="timeline-step-label">{step.label}</div>
                      </div>
                      {i < TIMELINE_STEPS.length - 1 && (
                        <div className={`timeline-connector${state === 'done' ? ' done' : ''}`} style={{ flex: 1 }} />
                      )}
                    </div>
                  );
                })}
              </div>
            )}

            {/* Lodging thumbnail */}
            {booking.lodging && (
              <div
                className="booking-receipt-thumb"
                onClick={() => booking.lodging?.slug && navigate(`/lodgings/${booking.lodging.slug}`)}
                style={{ cursor: 'pointer' }}
              >
                {thumb
                  ? <img src={thumb} alt={booking.lodging.title} />
                  : <div style={{ width: 80, height: 64, background: 'var(--color-surface-2)', borderRadius: 'var(--radius-md)', display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: '1.8rem', flexShrink: 0 }}>🏨</div>
                }
                <div className="booking-receipt-thumb-info">
                  <strong>{booking.lodging.title}</strong>
                  {booking.room && <span>Room: {booking.room.name}</span>}
                  <span style={{ color: 'var(--color-primary)', fontSize: '0.78rem', marginTop: 4, display: 'block' }}>View lodging →</span>
                </div>
              </div>
            )}

            {/* Itinerary grid */}
            <div className="booking-itinerary">
              <div className="booking-itinerary-cell">
                <div className="booking-itinerary-label">Check-in</div>
                <div className="booking-itinerary-val">{formatDate(booking.check_in)}</div>
                {booking.check_in_time && <div className="booking-itinerary-sub">From {booking.check_in_time}</div>}
              </div>
              <div className="booking-itinerary-cell">
                <div className="booking-itinerary-label">Check-out</div>
                <div className="booking-itinerary-val">{formatDate(booking.check_out)}</div>
                <div className="booking-itinerary-sub">Before 11:00 AM</div>
              </div>
              <div className="booking-itinerary-cell">
                <div className="booking-itinerary-label">Guests</div>
                <div className="booking-itinerary-val">{booking.guests ?? 1} guest{(booking.guests ?? 1) !== 1 ? 's' : ''}</div>
                <div className="booking-itinerary-sub">{nights} night{nights !== 1 ? 's' : ''}</div>
              </div>
            </div>

            {/* Price breakdown */}
            {booking.total_price != null && (
              <div className="booking-price-breakdown">
                <div style={{ fontWeight: 700, marginBottom: 12 }}>Price details</div>
                <div className="price-breakdown" style={{ borderTop: 'none', paddingTop: 0, marginTop: 0 }}>
                  {nights > 0 && nightlyTotal > 0 && (
                    <div className="price-breakdown-row">
                      <span className="price-breakdown-label">{formatPrice(Math.round(nightlyTotal / Math.max(nights, 1)), booking.currency)} × {nights} night{nights !== 1 ? 's' : ''}</span>
                      <span className="price-breakdown-value">{formatPrice(nightlyTotal, booking.currency)}</span>
                    </div>
                  )}
                  <div className="price-breakdown-row">
                    <span className="price-breakdown-label" title="Helps us run our platform">Service fee</span>
                    <span className="price-breakdown-value">{formatPrice(serviceFee, booking.currency)}</span>
                  </div>
                  <div className="price-breakdown-row total">
                    <span>Total (USD)</span>
                    <span>{formatPrice(booking.total_price, booking.currency)}</span>
                  </div>
                </div>
              </div>
            )}

            {/* Payment rules. Paying itself happens in the phone app. */}
            {booking.payment && (booking.payment.message || booking.payment.cancel_note || !!booking.payment.rules?.length) && (
              <div style={{ padding: '16px 24px', borderBottom: '1px solid var(--color-border)', fontSize: '0.9rem' }}>
                <div style={{ fontWeight: 700, marginBottom: 8 }}>Payment and cancellation</div>
                {booking.payment.due_at && !!booking.payment.rules?.length && <p><strong>Pay in the DaBroker phone app by {new Date(booking.payment.due_at).toLocaleString()} to keep this booking.</strong></p>}
                {booking.payment.message && <p>{booking.payment.message}</p>}
                {!!booking.payment.rules?.length && <ul style={{ margin: '8px 0 8px 20px', listStyle: 'disc' }}>{booking.payment.rules.map(rule => <li key={rule}>{rule}</li>)}</ul>}
                {booking.payment.cancel_note && <p>{booking.payment.cancel_note}</p>}
              </div>
            )}

            {/* Notes */}
            {booking.notes && (
              <div style={{ padding: '16px 24px', borderBottom: '1px solid var(--color-border)' }}>
                <div style={{ fontSize: '0.75rem', textTransform: 'uppercase', letterSpacing: '0.07em', color: 'var(--color-text-muted)', fontWeight: 700, marginBottom: 6 }}>Your note</div>
                <p style={{ color: 'var(--color-text-muted)', fontSize: '0.9rem' }}>{booking.notes}</p>
              </div>
            )}

            {/* Actions */}
            <div className="booking-actions">
              {(status === 'pending' || status === 'confirmed') && (
                <button
                  className="btn btn-danger btn-sm"
                  disabled={isCancelling}
                  onClick={() => {
                    if (status === 'confirmed') {
                      const reason = requestReason('cancel', booking.payment?.cancel_note);
                      if (reason) cancel(reason);
                    } else if (confirm('Cancel this booking? This cannot be undone.')) cancel(undefined);
                  }}
                  id="cancel-booking"
                >
                  {isCancelling ? 'Cancelling…' : <><XCircle size={14} /> Cancel booking</>}
                </button>
              )}
              {booking.lodging && (
                <button
                  className="btn btn-secondary btn-sm"
                  onClick={() => navigate(`/inquiries/new?lodging=${booking.lodging!.slug}`)}
                >
                  <MessageCircle size={14} /> Message host
                </button>
              )}
              {status === 'completed' && (
                <button className="btn btn-primary btn-sm">
                  <Star size={14} /> Leave a review
                </button>
              )}
            </div>

            {/* Booking reference */}
            <div style={{ padding: '12px 24px', background: 'var(--color-surface-2)', fontSize: '0.78rem', color: 'var(--color-text-muted)' }}>
              Booking reference: <strong style={{ color: 'var(--color-text)' }}>{booking.public_id}</strong>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
