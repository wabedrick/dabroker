<?php

namespace App\Services;

use App\Models\Booking;
use App\Models\Lodging;
use App\Models\LodgingRoom;
use Illuminate\Database\Eloquent\Builder;

class BookingInventory
{
    public function availableRooms(Lodging $lodging, ?LodgingRoom $room, string $start, string $end): int
    {
        if (! $lodging->is_available || ($room && ! $room->is_available)
            || $lodging->availability()->where('is_available', false)
                ->where('date', '>=', $start)->where('date', '<', $end)->exists()) {
            return 0;
        }

        $overlapping = Booking::query()
            ->where('lodging_id', $lodging->id)
            ->whereIn('status', ['confirmed', 'completed'])
            ->where('check_in', '<', $end)->where('check_out', '>', $start);

        $available = $lodging->total_rooms - $this->peakOccupancy(clone $overlapping, $start, $end);
        if ($room) {
            $roomBookings = $overlapping->where('lodging_room_id', $room->id);
            $available = min($available, $room->quantity - $this->peakOccupancy($roomBookings, $start, $end));
        }

        return max(0, $available);
    }

    private function peakOccupancy(Builder $query, string $start, string $end): int
    {
        $changes = [];
        foreach ($query->get(['check_in', 'check_out', 'rooms_count']) as $reservation) {
            $from = max($start, $reservation->check_in->toDateString());
            $until = min($end, $reservation->check_out->toDateString());
            $changes[$from] = ($changes[$from] ?? 0) + $reservation->rooms_count;
            $changes[$until] = ($changes[$until] ?? 0) - $reservation->rooms_count;
        }
        ksort($changes);
        $peak = $occupied = 0;
        foreach ($changes as $change) {
            $occupied += $change;
            $peak = max($peak, $occupied);
        }

        return $peak;
    }
}
