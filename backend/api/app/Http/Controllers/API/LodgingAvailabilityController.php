<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Http\Requests\Lodging\LodgingAvailabilityRequest;
use App\Models\Lodging;
use App\Services\BookingInventory;
use Carbon\Carbon;

class LodgingAvailabilityController extends Controller
{
    public function index(LodgingAvailabilityRequest $request, Lodging $lodging, BookingInventory $inventory)
    {
        $validated = $request->validated();

        $checkIn = Carbon::parse($validated['check_in']);
        $checkOut = Carbon::parse($validated['check_out']);

        $snapshot = $inventory->snapshot($lodging, $checkIn->toDateString(), $checkOut->toDateString());
        if (! empty($validated['lodging_room_id'])) {
            $room = collect($snapshot['rooms'])->firstWhere('id', $validated['lodging_room_id']);
            abort_unless($room, 404);
            $snapshot['available_rooms'] = $room['available_rooms'];
        }

        return response()->json($snapshot)->header('Cache-Control', 'private, no-store');
    }
}
