<?php

namespace App\Services;

use App\Models\Booking;
use App\Models\Lodging;
use App\Models\User;
use App\Notifications\AccountNotification;
use Illuminate\Support\Facades\DB;

class BookingStatusService
{
    public function __construct(private readonly BookingInventory $inventory, private readonly MarketplaceVerificationService $verification) {}

    public function change(Booking $booking, string $status, int $actorId, bool $hostDecision = false, ?string $reason = null): Booking
    {
        return DB::transaction(function () use ($booking, $status, $actorId, $hostDecision, $reason): Booking {
            $lodging = Lodging::query()->lockForUpdate()->findOrFail($booking->lodging_id);
            $booking = Booking::query()->lockForUpdate()->findOrFail($booking->id);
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
            }
            $previous = $booking->status;
            $booking->status = $status;
            $booking->save();
            $this->notifyOtherParty($booking, $lodging, $previous, $actorId);
            if ($status === 'cancelled') {
                app(MarketplacePaymentService::class)->reportRefundReview($booking);
            }

            return $booking;
        }, 3);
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
            'confirmed' => ['booking.confirmed', 'Booking confirmed', "Your booking at {$lodging->title} ({$dates}) is confirmed."],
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
