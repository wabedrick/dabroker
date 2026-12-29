<?php

namespace App\Actions\Account;

use App\Models\Auction;
use App\Models\Booking;
use App\Models\BookingSettlement;
use App\Models\Lodging;
use App\Models\PropertyOrganization;
use App\Models\User;
use App\Services\BookingPaymentService;

/**
 * What must be finished before an account can be erased, as sentences for the
 * account holder. Empty when nothing stands in the way. Only unsettled money
 * and commitments to other people count.
 */
class GetAccountDeletionBlockersAction
{
    /** @return list<string> */
    public function __invoke(User $user): array
    {
        $reasons = [
            'Administrator accounts cannot be deleted. Ask a super admin to remove your administrator role first.' => $user->hasAnyRole(['admin', 'super_admin']),
            'You have a paid stay that has not finished, or a refund on its way. Cancel the stay or wait until it is settled.' => $this->unsettled(Booking::query()->where('user_id', $user->id)),
            'A guest has paid for a stay with you and it is not settled yet. Complete or cancel the stay and wait for the payout or refund.' => $this->unsettled(Booking::query()->whereIn('lodging_id', $this->lodgingsOf($user))),
            'You are selling a property in an auction that already has bids. Wait until the auction ends.' => Auction::query()
                ->whereIn('status', ['scheduled', 'active'])->where('seller_id', $user->id)->has('bids')->exists(),
            'You have the highest bid in an open auction. Wait until the auction ends or someone outbids you.' => $this->leadsAnAuction($user),
            'Other people still work under the organization you represent. Remove them, or contact support to hand it over.' => PropertyOrganization::query()
                ->where('representative_id', $user->id)
                ->whereHas('members', fn ($members) => $members->whereNull('revoked_at')->where('user_id', '!=', $user->id))->exists(),
        ];

        return array_keys(array_filter($reasons));
    }

    private function lodgingsOf(User $user)
    {
        return Lodging::withTrashed()->where('host_id', $user->id)->select('id');
    }

    /** Paid bookings whose money has not reached whoever is owed it. */
    private function unsettled($bookings): bool
    {
        return $bookings->where(fn ($booking) => $booking
            ->whereIn('id', BookingSettlement::query()->select('booking_id')
                ->where(fn ($money) => $money->where('refund_status', 'due')->orWhereIn('payout_status', ['pending', 'held'])))
            ->orWhere(fn ($paid) => $paid
                ->whereHas('payment', fn ($payment) => $payment->whereIn('status', BookingPaymentService::PAID)->where('status', '!=', 'refunded'))
                ->whereNotIn('id', BookingSettlement::query()->select('booking_id'))))
            ->exists();
    }

    private function leadsAnAuction(User $user): bool
    {
        return Auction::query()->whereIn('status', ['scheduled', 'active'])
            ->whereHas('bids', fn ($bids) => $bids->where('user_id', $user->id))->get()
            ->contains(fn (Auction $auction) => (int) $auction->bids()->orderByDesc('amount')->orderBy('id')->value('user_id') === (int) $user->id);
    }
}
