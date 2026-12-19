<?php

namespace App\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class RatingResource extends JsonResource
{
    /**
     * Transform the resource into an array.
     *
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'rating' => $this->rating,
            'review' => $this->review,
            'created_at' => $this->created_at->toIso8601String(),
            // Reviews are public, so the reviewer is shown, never how to reach them.
            // These are the fields the released phone app needs to read a review.
            'user' => $this->whenLoaded('user', fn () => [
                'id' => $this->user->id,
                'name' => $this->user->name,
                'avatar' => $this->user->getFirstMediaUrl('avatar'),
                'preferred_role' => $this->user->preferred_role,
                'status' => $this->user->status,
                'created_at' => $this->user->created_at,
                'updated_at' => $this->user->updated_at,
            ]),
        ];
    }
}
