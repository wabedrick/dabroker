<?php

namespace App\Exceptions;

use Illuminate\Http\JsonResponse;
use RuntimeException;

/** A bid an auction cannot accept, rendered as the API's JSON error. */
class AuctionException extends RuntimeException
{
    /** @param  array<string, mixed>  $extra */
    private function __construct(string $message, private readonly int $status, private readonly array $extra = [])
    {
        parent::__construct($message);
    }

    public static function ownAuction(): self
    {
        return new self('Sellers cannot bid on their own auctions.', 422);
    }

    public static function identityRequired(): self
    {
        return new self('Verify your identity before bidding. Send your documents from your profile, and bid once staff approve them.',
            403, ['code' => 'identity_verification_required']);
    }

    public static function notActive(): self
    {
        return new self('Auction is not active', 400);
    }

    public static function bidTooLow(string $minimumNextBid): self
    {
        return new self('The bid is too low. Refresh the auction for the current minimum.', 422, ['minimum_next_bid' => $minimumNextBid]);
    }

    public static function bidTooHigh(string $maximumBid): self
    {
        return new self('This bid is far above the current price. Check the amount and try again.', 422, ['maximum_bid' => $maximumBid]);
    }

    public function render(): JsonResponse
    {
        return response()->json(['message' => $this->getMessage(), ...$this->extra], $this->status);
    }
}
