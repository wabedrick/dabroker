import type { Booking } from '@/types';

/** A date as YYYY-MM-DD in the visitor's own time zone. */
export function localDate(date: Date): string {
  return `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, '0')}-${String(date.getDate()).padStart(2, '0')}`;
}

const dayNumber = (date: string) => Date.parse(`${date.slice(0, 10)}T00:00:00Z`) / 86_400_000;

export const daysBetween = (from: string, to: string): number => Math.round(dayNumber(to) - dayNumber(from));

/** Nights of a stay, or 0 when the dates are missing or out of order. */
export function nightsBetween(checkIn?: string, checkOut?: string): number {
  if (!checkIn || !checkOut) return 0;
  const nights = daysBetween(checkIn, checkOut);
  return Number.isFinite(nights) ? Math.max(0, nights) : 0;
}

export interface StayChoice {
  lodgingId: string;
  roomId?: string;
  checkIn: string;
  checkOut: string;
  guests: number;
  rooms: number;
  notes?: string;
}

/** The names the server expects when a stay is requested. */
export function bookingRequest(stay: StayChoice) {
  return {
    lodging_id: stay.lodgingId,
    ...(stay.roomId ? { lodging_room_id: stay.roomId } : {}),
    check_in: stay.checkIn,
    check_out: stay.checkOut,
    guests_count: stay.guests,
    rooms_count: stay.rooms,
    ...(stay.notes?.trim() ? { notes: stay.notes.trim() } : {}),
  };
}

export type TripFilter = 'upcoming' | 'past' | 'cancelled';

/** The server sends every booking together, so the tabs sort them here. */
export function tripFilter(booking: Pick<Booking, 'status' | 'check_out'>, today: string): TripFilter {
  if (booking.status === 'cancelled' || booking.status === 'rejected') return 'cancelled';
  return booking.status === 'completed' || booking.check_out < today ? 'past' : 'upcoming';
}

export type NextStep = { kind: 'pay' | 'check_in'; booking: Booking; days: number };

/** Paying before a deadline comes first, then a confirmed check-in within three days. */
export function nextStep(bookings: Booking[], now: Date): NextStep | null {
  const today = localDate(now);
  const due = (booking: Booking) => (booking.payment?.due_at ? Date.parse(booking.payment.due_at) : Infinity);
  const unpaid = bookings.filter((booking) => booking.payment?.can_pay && due(booking) > now.getTime())
    .sort((a, b) => due(a) - due(b))[0];
  if (unpaid) return { kind: 'pay', booking: unpaid, days: daysBetween(today, unpaid.check_in) };
  const arriving = bookings
    .map((booking) => ({ booking, days: daysBetween(today, booking.check_in) }))
    .filter(({ booking, days }) => booking.status === 'confirmed' && days >= 0 && days <= 3)
    .sort((a, b) => a.days - b.days)[0];
  return arriving ? { kind: 'check_in', ...arriving } : null;
}
