<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Http\Requests\Booking\StoreBookingRequest;
use App\Http\Requests\Booking\UpdateBookingStatusRequest;
use App\Models\Booking;
use App\Models\Lodging;
use App\Services\BookingInventory;
use App\Services\BookingQuoteService;
use App\Services\BookingStatusService;
use App\Services\UserBlocks;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;

class BookingController extends Controller
{
    public function index(Request $request)
    {
        $bookings = $request->user()
            ->bookings()
            ->with([
                ...Booking::lodgingSummaryRelations(),
                'lodging.host.roles',
                'lodging.host.permissions',
                'lodging.host.media',
            ])
            ->latest()
            ->paginate(20);

        return \App\Http\Resources\BookingResource::collection($bookings);
    }

    public function hostIndex()
    {
        $bookings = Booking::managedBy(Auth::id())
            ->with([...Booking::lodgingSummaryRelations(), 'user.roles', 'user.permissions', 'user.media'])
            ->latest()
            ->paginate(20);

        return \App\Http\Resources\BookingResource::collection($bookings);
    }

    public function store(StoreBookingRequest $request, BookingInventory $inventory, BookingQuoteService $quotes, UserBlocks $userBlocks)
    {
        $validated = $request->validated();

        $lodging = Lodging::with('host')->where('public_id', $validated['lodging_id'])->firstOrFail();
        abort_if(in_array($lodging->type, Lodging::PROPERTY_ONLY_TYPES, true), 422, 'Apartments and hostels are listed under Properties.');
        abort_unless($lodging->acceptsGuests(), 422, 'This accommodation is not accepting bookings.');
        $userBlocks->assertCanInteract(Auth::id(), $lodging->host_id);
        if ($lodging->property_organization_id) {
            abort_unless(\App\Models\PropertyOrganization::whereKey($lodging->property_organization_id)
                ->authorizedFor($lodging->host_id)->exists(), 409, 'The accommodation currently has no authorized booking contact.');
        }
        $lodgingRoom = null;
        if (!empty($validated['lodging_room_id'])) {
            $lodgingRoom = \App\Models\LodgingRoom::where('public_id', $validated['lodging_room_id'])
                ->where('lodging_id', $lodging->id)
                ->firstOrFail();
        }

        $maxGuests = $lodgingRoom ? $lodgingRoom->capacity : $lodging->max_guests;
        if ($maxGuests && $validated['guests_count'] > ($maxGuests * $validated['rooms_count'])) {
            return response()->json([
                'message' => "These rooms can accommodate maximum " . ($maxGuests * $validated['rooms_count']) . " guests"
            ], 400);
        }

        $checkIn = Carbon::parse($validated['check_in'])->startOfDay();
        $checkOut = Carbon::parse($validated['check_out'])->startOfDay();

        $availableRooms = $inventory->availableRooms($lodging, $lodgingRoom, $checkIn->toDateString(), $checkOut->toDateString());

        if ($availableRooms < $validated['rooms_count']) {
            return response()->json([
                'message' => 'Not enough rooms available for selected dates. Available: ' . $availableRooms
            ], 400);
        }

        $quote = $quotes->quote($lodging, $lodgingRoom, (int) $checkIn->diffInDays($checkOut), $validated['rooms_count']);

        $booking = Booking::create([
            'user_id' => Auth::id(),
            'lodging_id' => $lodging->id,
            'lodging_room_id' => $lodgingRoom?->id,
            'check_in' => $checkIn,
            'check_out' => $checkOut,
            'guests_count' => $validated['guests_count'],
            'rooms_count' => $validated['rooms_count'],
            ...$quote,
            'status' => 'pending',
            'notes' => $validated['notes'] ?? null,
        ]);

        $booking->setRelation('lodging', $lodging);
        $booking->setRelation('user', Auth::user());

        // Notify the host
        if ($lodging->host) {
            try {
                $lodging->host->notify(new \App\Notifications\NewBookingNotification($booking));
            } catch (\Exception $e) {
                // Log error but don't fail the request
                \Illuminate\Support\Facades\Log::error('Failed to notify host', ['booking' => $booking->public_id, 'error_type' => $e::class]);
            }
        }

        return response()->json([
            'message' => 'Booking created successfully',
            'data' => new \App\Http\Resources\BookingResource($booking->load('lodging')),
        ], 201);
    }

    public function show(Booking $booking)
    {
        if ($booking->user_id !== Auth::id() && ! Booking::whereKey($booking->id)->managedBy(Auth::id())->exists()) {
            abort(403, 'Unauthorized');
        }

        $booking->load([
            ...Booking::lodgingSummaryRelations(),
            'user.media',
            'payment',
            'settlement',
            'lodging.host.roles',
            'lodging.host.media',
        ]);

        return response()->json(['data' => new \App\Http\Resources\BookingResource($booking)]);
    }

    public function update(UpdateBookingStatusRequest $request, Booking $booking, BookingStatusService $statuses)
    {
        $validated = $request->validated();

        $booking = $statuses->change($booking, $validated['status'], (int) Auth::id(), reason: $validated['reason'] ?? null);

        // BookingStatusService notifies the other party about the change.
        return response()->json([
            'message' => 'Booking updated successfully',
            'data' => new \App\Http\Resources\BookingResource($booking),
        ]);
    }
}
