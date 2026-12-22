<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Models\Booking;
use App\Http\Resources\BookingResource;
use App\Services\BookingStatusService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;

class HostBookingController extends Controller
{
    public function index(Request $request)
    {
        $query = Booking::managedBy(Auth::id())->latest()->orderByDesc('id');

        // The inbox needs no inventory, room photos or guest contact details.
        if ($request->query('view') === 'notifications') {
            return $query->with(['lodging:id,title', 'user:id,name'])
                ->paginate(20, ['id', 'public_id', 'lodging_id', 'user_id', 'status', 'check_in', 'check_out', 'created_at'])
                ->appends(['view' => 'notifications'])
                ->through(fn (Booking $booking) => [
                    'id' => $booking->id,
                    'public_id' => $booking->public_id,
                    'status' => $booking->status,
                    'check_in' => $booking->check_in?->toDateString(),
                    'check_out' => $booking->check_out?->toDateString(),
                    'created_at' => $booking->created_at?->toIso8601String(),
                    'lodging' => ['title' => $booking->lodging?->title],
                    'user' => ['name' => $booking->user?->name],
                ]);
        }

        $bookings = $query
            ->with([...Booking::lodgingSummaryRelations(), 'user.media'])
            ->paginate(20);

        return BookingResource::collection($bookings);
    }

    public function approve(Booking $booking, BookingStatusService $statuses): BookingResource
    {
        return new BookingResource($statuses->change($booking, 'confirmed', (int) Auth::id(), hostDecision: true));
    }

    public function reject(Request $request, Booking $booking, BookingStatusService $statuses): BookingResource
    {
        $data = $request->validate(['reason' => 'nullable|string|max:500']);

        return new BookingResource($statuses->change($booking, 'cancelled', (int) Auth::id(), hostDecision: true, reason: $data['reason'] ?? null));
    }
}
