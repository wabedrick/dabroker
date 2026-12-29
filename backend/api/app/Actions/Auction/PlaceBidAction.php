<?php

namespace App\Actions\Auction;

use App\Enums\PropertyStatus;
use App\Events\BidPlaced;
use App\Exceptions\AuctionException;
use App\Models\Auction;
use App\Models\Bid;
use App\Models\User;
use App\Notifications\AccountNotification;
use App\Services\AuctionLifecycle;
use App\Services\MarketplaceVerificationService;
use App\Services\UserBlocks;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

/**
 * Places a bid on a live auction, tells the seller and the bidder it replaced.
 * Bidders must have an approved identity, so bids made to push up a price can
 * be traced to a person.
 */
class PlaceBidAction
{
    public function __construct(
        private readonly AuctionLifecycle $lifecycle,
        private readonly MarketplaceVerificationService $verification,
        private readonly UserBlocks $userBlocks,
    ) {}

    public function __invoke(User $bidder, Auction $auction, string $amount, ?string $ipAddress, ?string $userAgent): Bid
    {
        throw_if($auction->seller_id === $bidder->id, AuctionException::ownAuction());
        $this->userBlocks->assertCanInteract($bidder->id, $auction->seller_id);

        return DB::transaction(function () use ($bidder, $auction, $amount, $ipAddress, $userAgent): Bid {
            $locked = $this->lockLiveAuction($auction);

            throw_if($this->verification->identityApproval($bidder) === null, AuctionException::identityRequired());

            $minimum = $locked->minimumNextBid();
            throw_if(bccomp($amount, $minimum, 2) < 0, AuctionException::bidTooLow($minimum));
            $maximum = $locked->maximumBidFor($bidder);
            throw_if(bccomp($amount, $maximum, 2) > 0, AuctionException::bidTooHigh($maximum));

            $previousLeader = $locked->bids()->orderByDesc('amount')->orderBy('id')->value('user_id');
            $bid = Bid::create([
                'public_id' => (string) Str::uuid(),
                'auction_id' => $locked->id,
                'user_id' => $bidder->id,
                'amount' => $amount,
                'ip_address' => $ipAddress,
                'user_agent' => $userAgent,
            ]);
            $locked->update(['current_price' => $amount]);
            $this->notify($locked, $amount, $previousLeader, $bidder);

            $bid->load('auction');
            $this->lifecycle->broadcast(new BidPlaced($bid), toOthers: true);

            return $bid;
        }, 3);
    }

    /** Locks the auction and its property, and refreshes its status before checking it is live. */
    private function lockLiveAuction(Auction $auction): Auction
    {
        $locked = Auction::where('id', $auction->id)->lockForUpdate()->firstOrFail();
        $locked->setRelation('property', $locked->property()->lockForUpdate()->first());
        abort_unless($locked->property?->status === PropertyStatus::Approved && $locked->property->is_available, 404);

        $locked = $this->lifecycle->refresh($locked);
        throw_if($locked->status !== 'active' || $locked->end_time <= now() || $locked->start_time > now(), AuctionException::notActive());

        return $locked;
    }

    private function notify(Auction $auction, string $amount, ?int $previousLeader, User $bidder): void
    {
        $title = $auction->property?->title ?? 'your auction';
        $price = strtoupper($auction->currency).' '.number_format((float) $amount, 2);
        $target = AccountNotification::target('auction', $auction->public_id);
        AccountNotification::send(User::find($auction->seller_id), new AccountNotification(
            'auction.bid_received', 'New bid', "A bid of {$price} was placed on {$title}.", $target,
        ));
        if ($previousLeader !== null && $previousLeader !== $bidder->id) {
            AccountNotification::send(User::find($previousLeader), new AccountNotification(
                'auction.outbid', 'You have been outbid', "Someone bid {$price} on {$title}. Bid again to stay in the lead.", $target,
            ));
        }
    }
}
