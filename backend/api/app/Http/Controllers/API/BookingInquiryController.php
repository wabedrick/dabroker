<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Models\Booking;
use App\Models\PropertyInquiry;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class BookingInquiryController extends Controller
{
    public function show(Request $request, Booking $booking): JsonResponse
    {
        $user = $request->user();
        $booking->load('lodging');

        // Authorization: User must be the guest or the host
        if ($user->id !== $booking->user_id && ! Booking::whereKey($booking->id)->managedBy($user->id)->exists()) {
            abort(403, 'You do not have access to this booking inquiry.');
        }

        // Prefer a real conversation over any empty drafts left by concurrent opens.
        $inquiry = PropertyInquiry::where('booking_id', $booking->id)
            ->withExists('messages')
            ->orderByDesc('messages_exists')
            ->oldest('id')
            ->first();

        // Only the first open needs a lock. Chat refreshes poll this endpoint.
        $inquiry ??= DB::transaction(function () use ($booking) {
            Booking::whereKey($booking->id)->lockForUpdate()->firstOrFail(['id']);

            return PropertyInquiry::firstOrCreate(['booking_id' => $booking->id], [
                'property_id' => null,
                'owner_id' => $booking->lodging->host_id,
                'sender_id' => $booking->user_id,
                'status' => PropertyInquiry::STATUS_OPEN,
                'contact_method' => 'app',
                'contact_value' => 'chat',
                'message' => 'Chat started',
                'buyer_read_at' => now(),
            ]);
        }, 3);
        $inquiry->makeHidden('messages_exists');

        // Load messages and related data
        $inquiry->load(['messages.sender:id,name,preferred_role', 'booking.lodging', 'booking.user:id,name,preferred_role']);

        return response()->json([
            'data' => $inquiry
        ]);
    }
}
