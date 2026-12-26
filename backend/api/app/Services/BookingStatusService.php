<?php

namespace App\Services;

use App\Models\Booking;
use App\Models\Lodging;
use App\Models\MarketplacePaymentIntent;
use App\Models\User;
use App\Notifications\AccountNotification;
use Illuminate\Support\Facades\DB;

class BookingStatusService
{
    public function __construct(private readonly BookingInventory $inventory, private readonly MarketplaceVerificationService $verification) {}

    public function change(Booking $booking, string $status, int $actorId, bool $hostDecision = false, ?string $reason = null): Booking
    {
        return DB::transaction(function () use ($booking, $status, $actorId, $hostDecision, $reason): Booking {
            $settlements = app(BookingSettlementService::class);
            $lodging = Lodging::query()->lockForUpdate()->findOrFail($booking->lodging_id);
            $booking = Booking::with('payment')->lockForUpdate()->findOrFail($booking->id);
            $isHost = (int) $lodging->host_id === $actorId;
            if ($isHost && $lodging->property_organization_id) {
                $isHost = $this->verification->organizationCanList($lodging->propertyOrganization, \App\Models\User::findOrFail($actorId));
            }
            abort_unless($isHost || (! $hostDecision && $status === 'cancelled' && (int) $booking->user_id === $actorId), 403);

            if ($booking->status === $status) {
                return $booking;
            }

            $allowed = match ($status) {
                'confirmed' => ['pending'],
                'cancelled' => $hostDecision ? ['pending'] : ['pending', 'confirmed'],
                'completed' => ['confirmed'],
                default => [],
            };
            abort_unless(in_array($booking->status, $allowed, true), 409, 'Invalid booking status transition.');

            if ($status === 'confirmed') {
                $this->checkInventory($booking, $lodging);
                $booking->confirmed_at = now();
                $booking->payment_terms = BookingTerms::current($lodging);
                if (app(BookingPaymentService::class)->online($booking->setRelation('lodging', $lodging))) {
                    $booking->payment_due_at = BookingTerms::of($booking)->paymentDueAt(now()->toImmutable());
                }
            }
            if ($status === 'cancelled') {
                if ($isHost || $booking->status === 'confirmed') {
                    $validatedReason = validator(
                        ['reason' => trim((string) $reason)],
                        ['reason' => 'required|string|max:500'],
                    )->validate()['reason'];
                    // The locked row includes every column. Never discard a required reason
                    // if the application was updated before the database migration.
                    abort_unless(array_key_exists('cancellation_reason', $booking->getAttributes()), 503,
                        'Cancellations and declines are temporarily unavailable. Please try again later.');
                    $booking->cancellation_reason = $validatedReason;
                }
                $booking->cancelled_at = now();
                $booking->cancelled_by = (int) $booking->user_id === $actorId ? 'guest' : 'host';
                $settlements->assertCancellable($booking, $booking->cancelled_by);
            }
            if ($status === 'completed' && $booking->payment?->status === 'paid') {
                // Otherwise a host could mark a paid stay completed to stop the guest cancelling it.
                abort_if(BookingTerms::of($booking)->arrivalOpensAt()->isFuture(), 409, 'A paid stay cannot be completed before check-in.');
            }
            $previous = $booking->status;
            $booking->status = $status;
            $booking->save();
            $this->notifyOtherParty($booking, $lodging, $previous, $actorId);
            if ($status === 'cancelled') {
                $settlements->cancel($booking);
                $this->reportRepeatCancellations($booking, $lodging, $previous);
            }

            return $booking;
        }, 3);
    }

    /** Frees the dates of a confirmed booking that was not paid in time. Returns whether it was released. */
    public function releaseUnpaid(Booking $booking): bool
    {
        return DB::transaction(function () use ($booking): bool {
            $lodging = Lodging::withTrashed()->lockForUpdate()->findOrFail($booking->lodging_id);
            $current = Booking::query()->lockForUpdate()->findOrFail($booking->id);
            $paid = MarketplacePaymentIntent::where('booking_id', $current->id)->whereIn('status', BookingPaymentService::PAID)->lockForUpdate()->exists();
            if ($paid || $current->status !== 'confirmed' || ! $current->payment_due_at?->isPast()) {
                return false;
            }
            $current->forceFill(['status' => 'cancelled', 'cancelled_at' => now(), 'cancelled_by' => 'system',
                'cancellation_reason' => 'The booking was not paid in time.'])->save();
            $dates = $current->check_in->toFormattedDateString().' – '.$current->check_out->toFormattedDateString();
            $target = AccountNotification::target('booking', $current->public_id);
            AccountNotification::send(User::find($current->user_id), new AccountNotification('booking.unpaid', 'Booking released',
                "Your booking at {$lodging->title} ({$dates}) was cancelled because it was not paid in time. You can book again if the dates are free.", $target));
            AccountNotification::send(User::find($lodging->host_id), new AccountNotification('booking.unpaid', 'Booking released',
                "The guest did not pay for their booking at {$lodging->title} ({$dates}) in time, so the dates are free again.", $target));

            return true;
        }, 3);
    }

    /** Hosts are not fined for cancelling, but staff hear about it when it keeps happening. */
    private function reportRepeatCancellations(Booking $booking, Lodging $lodging, string $previous): void
    {
        if ($booking->cancelled_by !== 'host' || $previous !== 'confirmed') {
            return;
        }
        ['count' => $limit, 'days' => $days] = config('bookings.host_cancellation_alert');
        $count = Booking::where('cancelled_by', 'host')->whereNotNull('confirmed_at')->where('cancelled_at', '>', now()->subDays($days))
            ->whereHas('lodging', fn ($query) => $query->withTrashed()->where('host_id', $lodging->host_id))->count();
        if ($count >= $limit) {
            AccountNotification::staff(new AccountNotification('booking.host_cancellations', 'Host keeps cancelling',
                "The host of {$lodging->title} cancelled {$count} confirmed bookings in the last {$days} days."));
        }
    }

    /** Tells the guest about host decisions, and the host about guest cancellations. */
    private function notifyOtherParty(Booking $booking, Lodging $lodging, string $previous, int $actorId): void
    {
        $dates = $booking->check_in->toFormattedDateString().' – '.$booking->check_out->toFormattedDateString();
        $reason = isset($booking->cancellation_reason) ? " Reason: {$booking->cancellation_reason}" : '';
        $target = AccountNotification::target('booking', $booking->public_id);
        if ((int) $booking->user_id === $actorId) {
            if ($booking->status !== 'cancelled' || (int) $lodging->host_id === $actorId) {
                return;
            }
            $guest = User::find($booking->user_id)?->name ?? 'A guest';
            AccountNotification::send(User::find($lodging->host_id), new AccountNotification(
                'booking.cancelled_by_guest', 'Booking cancelled',
                "{$guest} cancelled their booking at {$lodging->title} ({$dates}).{$reason}", $target,
            ));

            return;
        }
        [$type, $title, $body] = match ($booking->status) {
            'confirmed' => ['booking.confirmed', 'Booking confirmed', "Your booking at {$lodging->title} ({$dates}) is confirmed."
                .($booking->payment_due_at ? ' Pay by '.BookingTerms::of($booking)->local($booking->payment_due_at).' to keep it.' : '')],
            'cancelled' => $previous === 'pending'
                ? ['booking.declined', 'Booking request declined', "The host declined your booking request at {$lodging->title} ({$dates}).{$reason}"]
                : ['booking.cancelled_by_host', 'Booking cancelled', "The host cancelled your booking at {$lodging->title} ({$dates}).{$reason}"],
            'completed' => ['booking.completed', 'Stay completed', "Your stay at {$lodging->title} is complete. You can now leave a rating."],
            default => [null, null, null],
        };
        if ($type !== null) {
            AccountNotification::send(User::find($booking->user_id), new AccountNotification($type, $title, $body, $target));
        }
    }

    private function checkInventory(Booking $booking, Lodging $lodging): void
    {
        $room = $booking->lodging_room_id ? $booking->lodgingRoom()->lockForUpdate()->firstOrFail() : null;
        $available = $this->inventory->availableRooms(
            $lodging, $room, $booking->check_in->toDateString(), $booking->check_out->toDateString(),
        );
        abort_if($available < $booking->rooms_count, 409, 'Not enough rooms available for selected dates.');
    }
}
