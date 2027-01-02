import React from 'react';
import { Link } from 'react-router-dom';
import ListingPhoto from '@/components/listings/ListingPhoto';
import { nightsBetween } from '@/lib/booking';
import { capitalize, formatDate, formatPrice, getBookingStatusColor } from '@/lib/utils';
import type { Booking } from '@/types';

export const stayDates = (booking: Booking) => {
  const nights = nightsBetween(booking.check_in, booking.check_out);
  return `${formatDate(booking.check_in)} to ${formatDate(booking.check_out)}, ${nights} ${nights === 1 ? 'night' : 'nights'}`;
};
export const guestCount = (booking: Booking) => `${booking.guests_count ?? 1} ${(booking.guests_count ?? 1) === 1 ? 'guest' : 'guests'}`;

/** One booking in a list, for the guest and for the host. */
export default function BookingRow({ booking, title, children }: { booking: Booking; title?: string; children?: React.ReactNode }) {
  return (
    <article className="record">
      <div className="thumb"><ListingPhoto media={booking.lodging?.media} kind="lodging" size={26} /></div>
      <div className="record-main">
        <div className="row spread" style={{ gap: 8 }}>
          <h2 className="record-title">{title ?? booking.lodging?.title ?? 'Booking'}</h2>
          <span className={`badge ${getBookingStatusColor(booking.status)}`}>{capitalize(booking.status)}</span>
        </div>
        {title && <p className="small muted">{booking.lodging?.title}</p>}
        <p className="small muted">{stayDates(booking)}</p>
        <p className="small muted">{guestCount(booking)}{booking.lodging_room && `, ${booking.lodging_room.name}`}</p>
        {booking.total_price != null && <strong>{formatPrice(booking.total_price, booking.price_currency)}</strong>}
        <Link className="record-link" to={`/bookings/${booking.public_id}`} aria-label={`Open booking: ${title ?? booking.lodging?.title ?? ''}`} />
      </div>
      {children && <div className="record-actions">{children}</div>}
    </article>
  );
}
