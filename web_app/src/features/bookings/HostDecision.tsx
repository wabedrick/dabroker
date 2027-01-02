import { useMutation, useQueryClient } from '@tanstack/react-query';
import toast from 'react-hot-toast';
import { bookingsApi } from '@/api/bookings';
import { extractApiError } from '@/lib/utils';
import type { Booking } from '@/types';
import { requestReason } from './bookingReason';

/** The host's answer to a booking request. */
export default function HostDecision({ booking }: { booking: Booking }) {
  const queryClient = useQueryClient();
  const settle = (message: string) => ({
    onSuccess: () => toast.success(message),
    onError: (error: unknown) => { toast.error(extractApiError(error)); },
    onSettled: () => {
      for (const key of ['host-bookings', 'booking', 'notif-counters']) void queryClient.invalidateQueries({ queryKey: [key] });
    },
  });
  const approve = useMutation({ mutationFn: () => bookingsApi.approve(booking.public_id), ...settle('Booking approved.') });
  const decline = useMutation({ mutationFn: (reason: string) => bookingsApi.reject({ publicId: booking.public_id, reason }), ...settle('Booking declined.') });
  const busy = approve.isPending || decline.isPending;
  return <>
    <button type="button" className="btn btn-primary btn-sm" disabled={busy} onClick={() => approve.mutate()}>Approve</button>
    <button type="button" className="btn btn-outline btn-sm" disabled={busy} onClick={() => { const reason = requestReason('decline'); if (reason) decline.mutate(reason); }}>Decline</button>
  </>;
}
