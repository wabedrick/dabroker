<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Models\Lodging;
use App\Services\BookingInventory;
use Carbon\Carbon;
use Illuminate\Http\Request;

class LodgingAvailabilityController extends Controller
{
    public function index(Request $request, Lodging $lodging, BookingInventory $inventory)
    {
        $validated = $request->validate([
            'check_in' => 'required|date',
            'check_out' => 'required|date|after:check_in',
        ]);

        $checkIn = Carbon::parse($validated['check_in']);
        $checkOut = Carbon::parse($validated['check_out']);

        $availableRooms = $inventory->availableRooms($lodging, null, $checkIn->toDateString(), $checkOut->toDateString());

        return response()->json(['available_rooms' => $availableRooms]);
    }
}
