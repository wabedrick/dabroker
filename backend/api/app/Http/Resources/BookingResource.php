<?php

namespace App\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class BookingResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        $availableRooms = $this->lodging && $this->check_in && $this->check_out
            ? app(\App\Services\BookingInventory::class)->availableRooms(
                $this->lodging, $this->lodgingRoom,
                $this->check_in->toDateString(), $this->check_out->toDateString(),
            ) : null;

        return [
            'id' => (int) $this->id,
            'public_id' => $this->public_id,
            'user_id' => isset($this->user_id) ? (int) $this->user_id : null,
            'lodging_id' => isset($this->lodging_id) ? (int) $this->lodging_id : null,
            'lodging_room_id' => isset($this->lodging_room_id) ? (int) $this->lodging_room_id : null,
            'check_in' => $this->check_in?->toDateString(),
            'check_out' => $this->check_out?->toDateString(),
            'check_in_time' => \App\Services\BookingTerms::of($this->resource)->checkInTime(),
            'guests_count' => isset($this->guests_count) ? (int) $this->guests_count : null,
            'rooms_count' => isset($this->rooms_count) ? (int) $this->rooms_count : null,
            'price_currency' => $this->resource->getAttribute('price_currency'),
            'commission_basis_points' => $this->when(
                $request->user()?->id === $this->lodging?->host_id,
                fn () => $this->resource->getAttribute('commission_basis_points'),
            ),
            'commission_amount' => $this->when(
                $request->user()?->id === $this->lodging?->host_id,
                fn () => $this->resource->getAttribute('commission_amount'),
            ),
            'total_price' => isset($this->total_price) ? (float) $this->total_price : null,
            'taxes_included' => false,
            'available_rooms' => isset($availableRooms) ? (int) $availableRooms : null,
            'status' => $this->status,
            // Loaded only for a single booking, to keep lists free of extra queries.
            'payment' => $this->when($this->resource->relationLoaded('payment'),
                fn () => app(\App\Services\BookingPaymentService::class)->summary($this->resource, $request->user())),
            'cancellation_reason' => $this->cancellation_reason ?? null,
            'notes' => $this->notes,
            'lodging' => new LodgingResource($this->whenLoaded('lodging')),
            'lodging_room' => new LodgingRoomResource($this->whenLoaded('lodgingRoom')),
            // The guest as the host needs them: who booked and how to email them.
            // The remaining keys are the ones the released phone app requires.
            'user' => $this->whenLoaded('user', fn () => [
                'id' => $this->user->id,
                'name' => $this->user->name,
                'email' => $this->user->email,
                'avatar' => $this->user->getFirstMediaUrl('avatar'),
                'preferred_role' => $this->user->preferred_role ?? 'user',
                'status' => $this->user->status,
                'created_at' => $this->user->created_at,
                'updated_at' => $this->user->updated_at,
            ]),
            'created_at' => $this->created_at?->toIso8601String(),
            'updated_at' => $this->updated_at?->toIso8601String(),
        ];
    }
}
