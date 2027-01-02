import assert from 'node:assert/strict';
import test from 'node:test';
import { bookingRequest, localDate, nextStep, nightsBetween, tripFilter } from '../src/lib/booking.ts';

test('a stay is requested with the names the server validates', () => {
  const stay = { lodgingId: 'lodge-1', checkIn: '2027-02-01', checkOut: '2027-02-03', guests: 3, rooms: 2 };
  assert.deepEqual(bookingRequest(stay), { lodging_id: 'lodge-1', check_in: '2027-02-01', check_out: '2027-02-03', guests_count: 3, rooms_count: 2 });
  assert.deepEqual(bookingRequest({ ...stay, roomId: 'room-9', notes: '  Late arrival ' }), {
    lodging_id: 'lodge-1', lodging_room_id: 'room-9', check_in: '2027-02-01', check_out: '2027-02-03', guests_count: 3, rooms_count: 2, notes: 'Late arrival',
  });
});

test('nights are whole days and never negative', () => {
  assert.equal(nightsBetween('2027-03-27', '2027-03-30'), 3);
  assert.equal(nightsBetween('2027-03-30', '2027-03-27'), 0);
  assert.equal(nightsBetween('2027-03-30', ''), 0);
  assert.equal(localDate(new Date(2027, 0, 2, 23, 59)), '2027-01-02');
});

test('trips are sorted into upcoming, past and cancelled', () => {
  const today = '2027-01-02';
  assert.equal(tripFilter({ status: 'confirmed', check_out: '2027-01-02' }, today), 'upcoming');
  assert.equal(tripFilter({ status: 'pending', check_out: '2027-02-02' }, today), 'upcoming');
  assert.equal(tripFilter({ status: 'confirmed', check_out: '2027-01-01' }, today), 'past');
  assert.equal(tripFilter({ status: 'completed', check_out: '2027-02-01' }, today), 'past');
  for (const status of ['cancelled', 'rejected']) assert.equal(tripFilter({ status, check_out: '2027-02-01' }, today), 'cancelled');
});

test('paying before a deadline comes before the next check-in', () => {
  const now = new Date(2027, 0, 2, 12);
  const arriving = { public_id: 'a', status: 'confirmed', check_in: '2027-01-04' };
  const unpaid = { public_id: 'b', status: 'confirmed', check_in: '2027-03-01', payment: { can_pay: true, due_at: '2027-01-03T12:00:00Z' } };
  assert.deepEqual([nextStep([arriving, unpaid], now).kind, nextStep([arriving, unpaid], now).booking.public_id], ['pay', 'b']);
  assert.deepEqual([nextStep([arriving], now).kind, nextStep([arriving], now).days], ['check_in', 2]);
  assert.equal(nextStep([{ ...unpaid, payment: { can_pay: true, due_at: '2027-01-01T12:00:00Z' } }], now), null);
  assert.equal(nextStep([{ ...arriving, check_in: '2027-01-09' }, { ...arriving, status: 'pending' }], now), null);
});
