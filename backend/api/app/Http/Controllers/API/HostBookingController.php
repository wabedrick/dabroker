<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Models\Booking;
use App\Http\Resources\BookingResource;
use App\Services\BookingStatusService;
use Illuminate\Support\Facades\Auth;

class HostBookingController extends Controller
{
    public function index()
    {
        $bookings = Booking::whereHas('lodging', function ($query) {
            $query->where('host_id', Auth::id());
        })
            ->with(['lodging', 'user', 'user.roles', 'user.permissions'])
            ->latest()
            ->paginate(20);

        return \App\Http\Resources\BookingResource::collection($bookings);
    }

    public function approve(Booking $booking, BookingStatusService $statuses): BookingResource
    {
        return new BookingResource($statuses->change($booking, 'confirmed', (int) Auth::id(), hostDecision: true));
    }

    public function reject(Booking $booking, BookingStatusService $statuses): BookingResource
    {
        return new BookingResource($statuses->change($booking, 'cancelled', (int) Auth::id(), hostDecision: true));
    }
}
