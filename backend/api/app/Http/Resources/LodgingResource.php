<?php

namespace App\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class LodgingResource extends JsonResource
{
    /** Normalize legacy rule flags and textual rules to the public list contract. */
    private function formatRules(): ?array
    {
        if ($this->rules === null) {
            return null;
        }

        $rules = [];
        foreach ($this->rules as $name => $value) {
            if (is_string($value) && trim($value) !== '') {
                $rules[] = trim($value);
            } elseif ($value === true && is_string($name)) {
                $rules[] = ucfirst(str_replace(['_', '-'], ' ', $name));
            }
        }

        return $rules;
    }

    private function stayQuote(Request $request): ?array
    {
        if (! $request->filled('check_in') || ! $request->filled('check_out') || ! $this->price_per_night) {
            return null;
        }
        if (! is_string($request->input('check_in')) || ! is_string($request->input('check_out'))) {
            return null;
        }
        try {
            $start = \Carbon\CarbonImmutable::createFromFormat('!Y-m-d', $request->input('check_in'));
            $end = \Carbon\CarbonImmutable::createFromFormat('!Y-m-d', $request->input('check_out'));
            if (! $start || ! $end || $start->toDateString() !== $request->input('check_in') || $end->toDateString() !== $request->input('check_out')) {
                return null;
            }
            $nights = (int) $start->diffInDays($end);
            if ($nights < 1 || $nights > 366) {
                return null;
            }
            $quote = app(\App\Services\BookingQuoteService::class)->quote($this->resource, null, $nights, 1);

            return ['total' => $quote['total_price'], 'currency' => $quote['price_currency'], 'nights' => $nights,
                'rooms' => 1, 'basis' => 'listing_rate'];
        } catch (\Carbon\Exceptions\InvalidFormatException $error) {
            return null;
        }
    }

    public function toArray(Request $request): array
    {
        $organization = $this->resource->getAttribute('property_organization_id')
            ? app(\App\Services\MarketplaceVerificationService::class)->publicOrganization($this->resource)
            : null;

        $reviewedAt = app(\App\Services\MarketplaceVerificationService::class)->ownershipReviewDate($this->resource);

        return [
            'is_favorited' => (bool) ($this->resource->getAttributes()['is_favorited'] ?? false),
            'stay_quote' => $this->stayQuote($request),
            'verified_at' => $reviewedAt,
            'ownership_evidence_reviewed' => $reviewedAt !== null,
            'owning_organization' => $organization,
            'identity_checks' => $this->whenHas('identity_checks'),
            'id' => $this->public_id,
            'host_id' => $this->host_id,
            'title' => $this->title,
            'slug' => $this->slug,
            'type' => $this->type,
            'status' => $this->status,
            'is_available' => $this->is_available,
            'price_per_night' => $this->price_per_night,
            'currency' => $this->currency,
            'max_guests' => $this->max_guests,
            'total_rooms' => $this->total_rooms,
            'check_in_time' => $this->resource->checkInTime(),
            'description' => $this->description,
            'address' => $this->address,
            'city' => $this->city,
            'state' => $this->state,
            'country' => $this->country,
            'postal_code' => $this->postal_code,
            'latitude' => $this->latitude,
            'longitude' => $this->longitude,
            'amenities' => $this->amenities,
            'rules' => $this->formatRules(),
            'published_at' => $this->published_at,
            'approved_at' => $this->approved_at,
            'host' => $this->whenLoaded('host', fn () => [
                'id' => $this->host->id,
                'name' => $organization['legal_name'] ?? $this->host->name,
                'avatar' => $this->host->getFirstMediaUrl('avatar'),
                'preferred_role' => $this->host->preferred_role,
                'is_superhost' => $organization === null && $this->host->hasRole('superhost'),
            ]),
            'approver' => new UserResource($this->whenLoaded('approver')),
            'rooms' => LodgingRoomResource::collection($this->whenLoaded('rooms')),
            'media' => $this->whenLoaded('media', function () {
                return $this->getMedia('gallery')->sortBy('order_column')->values()->map(function ($media) {
                    try {
                        $url = $media->getFullUrl();
                    } catch (\Throwable $e) {
                        $url = asset('images/placeholders/lodging.jpg');
                    }

                    return [
                        'id' => $media->uuid,
                        'url' => $url,
                        'thumb_url' => $url,
                        'preview_url' => $url,
                    ];
                });
            }),
            'created_at' => $this->created_at,
            'updated_at' => $this->updated_at,
            'average_rating' => $this->averageRating(),
            'ratings_count' => $this->ratingsCount(),
            'distance' => $this->when(isset($this->distance), function () {
                return round($this->distance, 1);
            }),
        ];
    }
}
