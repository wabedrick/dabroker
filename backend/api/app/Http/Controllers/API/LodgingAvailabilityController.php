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
        $user = $request->user('sanctum');
        $staff = $user && ($user->hasRole('admin') || $user->hasRole('super_admin'));
        abort_unless(($user && (int) $user->id === (int) $lodging->host_id) || $staff
            || ($lodging->status === 'approved' && $lodging->is_available && ! in_array($lodging->type, Lodging::PROPERTY_ONLY_TYPES, true)), 404);
        $validated = $request->validate([
            'check_in' => 'required|date',
            'check_out' => 'required|date|after:check_in',
            'lodging_room_id' => 'nullable|uuid',
        ]);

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
