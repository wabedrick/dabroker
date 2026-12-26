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
            'currency' => $this->currency,
            'starting_price' => $this->starting_price,
            'current_price' => $this->current_price,
            'status' => $this->status,
            'viewer_bid_status' => $this->when(
                $request->user('sanctum') !== null && array_key_exists('viewer_has_bid', $this->resource->getAttributes()),
                fn () => $this->viewerBidStatus((int) $request->user('sanctum')->id),
            ),
            // Only identity-verified people may bid. Sent with one auction, not with lists.
            'viewer_identity_verified' => $this->whenHas('viewer_identity_verified'),
            'bid_count' => $this->whenCounted('bids'),
            'property' => PropertyResource::make($this->whenLoaded('property')),
            'highest_bid' => BidResource::make($this->whenLoaded('highestBid')),
            'bids' => BidResource::collection($this->whenLoaded('bids')),
        ];
    }

    private function viewerBidStatus(int $viewer): string
    {
        if ((int) $this->seller_id === $viewer) {
            return 'owner';
        }
        if (! $this->resource->getAttribute('viewer_has_bid')) {
            return 'none';
        }
        $highest = $this->highestBid;

        return match ($this->status) {
            'completed' => $highest && (int) $highest->id === (int) $this->winning_bid_id && (int) $highest->user_id === $viewer ? 'won' : 'not_selected',
            'unsold' => 'unsold',
            'cancelled' => 'cancelled',
            'ended' => 'closed',
            default => $highest && (int) $highest->user_id === $viewer ? 'leading' : 'outbid',
        };
    }
}
