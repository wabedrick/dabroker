<?php

namespace App\Services;

use App\Models\Booking;
use App\Models\Lodging;
use Illuminate\Support\Facades\DB;

class BookingStatusService
{
    public function __construct(private readonly BookingInventory $inventory, private readonly MarketplaceVerificationService $verification) {}

    public function change(Booking $booking, string $status, int $actorId, bool $hostDecision = false): Booking
    {
        return DB::transaction(function () use ($booking, $status, $actorId, $hostDecision): Booking {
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
                $booking->cancelled_at = now();
            }
            $booking->status = $status;
            $booking->save();

            return $booking;
        }, 3);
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
