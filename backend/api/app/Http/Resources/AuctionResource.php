<?php

namespace App\Http\Resources;

use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

class AuctionResource extends JsonResource
{
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'public_id' => $this->public_id,
            'seller_id' => $this->seller_id,
            'server_time' => now()->toJSON(),
            'bid_increment' => $this->resource->bidIncrement(),
            'minimum_next_bid' => $this->resource->minimumNextBid(),
            'start_time' => $this->start_time?->toJSON(),
            'end_time' => $this->end_time?->toJSON(),
            'currency' => $this->whenLoaded('property', fn () => $this->property->currency),
            'starting_price' => $this->starting_price,
            'current_price' => $this->current_price,
            'status' => $this->status,
            'bid_count' => $this->whenCounted('bids'),
            'property' => PropertyResource::make($this->whenLoaded('property')),
            'highest_bid' => BidResource::make($this->whenLoaded('highestBid')),
            'bids' => BidResource::collection($this->whenLoaded('bids')),
        ];
    }
}
