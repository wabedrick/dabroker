<?php

namespace App\Actions\Account;

use App\Models\Auction;
use App\Models\Booking;
use App\Models\Lodging;
use App\Models\MarketplaceSubscription;
use App\Models\User;
use App\Notifications\AccountNotification;
use Illuminate\Support\Facades\DB;

/**
 * Ends what other people still expect from an account about to be erased, and
 * tells them. Paid stays and auctions with bids never get this far.
 */
class CloseAccountCommitmentsAction
{
    public function __invoke(User $user): void
    {
        $this->cancelBookings($user);

        Auction::query()->where('seller_id', $user->id)->whereIn('status', ['scheduled', 'active'])->update(['status' => 'cancelled']);
        MarketplaceSubscription::query()->where('user_id', $user->id)->whereIn('status', ['trialing', 'active'])
            ->whereNull('cancelled_at')->update(['cancelled_at' => now(), 'status' => 'expired']);
        DB::table('property_organization_members')->where('user_id', $user->id)->whereNull('revoked_at')->update(['revoked_at' => now()]);
    }

    /** Unpaid bookings that have not ended, on either side. */
    private function cancelBookings(User $user): void
    {
        $lodgings = Lodging::withTrashed()->where('host_id', $user->id)->pluck('id');
        Booking::query()->whereIn('status', ['pending', 'confirmed'])->whereDate('check_out', '>', today())
            ->where(fn ($booking) => $booking->where('user_id', $user->id)->orWhereIn('lodging_id', $lodgings))
            ->lockForUpdate()->get()
            ->each(function (Booking $booking) use ($user): void {
                $byGuest = (int) $booking->user_id === (int) $user->id;
                $booking->forceFill([
                    'status' => 'cancelled', 'cancelled_at' => now(), 'cancelled_by' => $byGuest ? 'guest' : 'host',
                    'cancellation_reason' => $byGuest ? 'The guest closed their account.' : 'The host closed their account.',
                ])->save();
                $lodging = Lodging::withTrashed()->find($booking->lodging_id);
                $dates = $booking->check_in->toFormattedDateString().' – '.$booking->check_out->toFormattedDateString();
                AccountNotification::send(User::find($byGuest ? $lodging?->host_id : $booking->user_id), new AccountNotification(
                    $byGuest ? 'booking.cancelled_by_guest' : 'booking.cancelled_by_host', 'Booking cancelled',
                    "The booking at {$lodging?->title} ({$dates}) was cancelled because the ".($byGuest ? 'guest' : 'host').' closed their account.',
                    AccountNotification::target('booking', $booking->public_id),
                ));
            });
    }
}
