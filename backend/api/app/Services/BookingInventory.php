<?php

namespace App\Services;

use App\Models\Booking;
use App\Models\Lodging;
use App\Models\LodgingRoom;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Collection;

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

    /** One booking snapshot keeps total and room-type counts consistent. */
    public function snapshot(Lodging $lodging, string $start, string $end): array
    {
        $lodging->loadMissing('rooms');
        $blocked = ! $lodging->is_available || $lodging->availability()->where('is_available', false)
            ->where('date', '>=', $start)->where('date', '<', $end)->exists();
        $bookings = Booking::where('lodging_id', $lodging->id)->whereIn('status', ['confirmed', 'completed'])
            ->where('check_in', '<', $end)->where('check_out', '>', $start)
            ->get(['lodging_room_id', 'check_in', 'check_out', 'rooms_count']);
        $available = $blocked ? 0 : max(0, $lodging->total_rooms - $this->peakOccupancy($bookings, $start, $end));

        return ['check_in' => $start, 'check_out' => $end, 'available_rooms' => $available,
            'rooms' => $lodging->rooms->map(function (LodgingRoom $room) use ($bookings, $start, $end, $available, $blocked) {
                return ['id' => $room->public_id, 'name' => $room->name, 'room_type' => $room->room_type,
                    'total_rooms' => (int) $room->quantity,
                    'available_rooms' => $blocked || ! $room->is_available ? 0
                        : max(0, min($available, $room->quantity - $this->peakOccupancy($bookings->where('lodging_room_id', $room->id), $start, $end)))];
            })->values()->all()];
    }

    private function peakOccupancy(Builder|Collection $query, string $start, string $end): int
    {
        $changes = [];
        $reservations = $query instanceof Builder ? $query->get(['check_in', 'check_out', 'rooms_count']) : $query;
        foreach ($reservations as $reservation) {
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
