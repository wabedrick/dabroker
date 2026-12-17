<?php

namespace App\Services;

use App\Events\AuctionUpdated;
use App\Models\Auction;
use Illuminate\Support\Facades\DB;

class AuctionLifecycle
{
    public function broadcast(AuctionUpdated|\App\Events\BidPlaced $event, bool $toOthers = false): void
    {
        DB::afterCommit(function () use ($event, $toOthers): void {
            try {
                if ($toOthers) {
                    $event->dontBroadcastToCurrentUser();
                }
                event($event);
            } catch (\Throwable $error) {
                // HTTP polling still reflects the committed result if a broadcaster is offline.
                \Illuminate\Support\Facades\Log::warning('Auction broadcast unavailable after commit.', [
                    'event' => get_class($event), 'exception' => get_class($error),
                ]);
            }
        });
    }

    public function refreshDue(): void
    {
        Auction::query()->whereIn('status', ['scheduled', 'active'])
            ->where(fn ($query) => $query->where('end_time', '<=', now())->orWhere(fn ($scheduled) => $scheduled->where('status', 'scheduled')->where('start_time', '<=', now())))
            ->chunkById(100, function ($auctions): void {
                foreach ($auctions as $auction) {
                    $this->refresh($auction);
                }
            });
    }

    public function refresh(Auction $candidate): Auction
    {
        return DB::transaction(function () use ($candidate): Auction {
            $auction = Auction::query()->lockForUpdate()->findOrFail($candidate->id);
            if (! in_array($auction->status, ['scheduled', 'active'], true)) {
                return $auction;
            }
            if ($auction->end_time <= now()) {
                $highest = $auction->bids()->orderByDesc('amount')->orderBy('id')->first();
                $sold = $highest && ($auction->reserve_price === null || bccomp($highest->amount, $auction->reserve_price, 2) >= 0);
                $auction->update(['status' => $sold ? 'completed' : 'unsold', 'winning_bid_id' => $sold ? $highest->id : null]);
                $this->broadcast(new AuctionUpdated($auction));
                $this->notifyClosed($auction, $sold ? $highest : null);
            } elseif ($auction->status === 'scheduled' && $auction->start_time <= now()
                && $auction->property?->status === \App\Enums\PropertyStatus::Approved && $auction->property->is_available) {
                $auction->update(['status' => 'active']);
                $this->broadcast(new AuctionUpdated($auction));
            }

            return $auction;
        }, 3);
    }

    /** Tells the seller how the auction ended and the winner that they won. */
    private function notifyClosed(Auction $auction, ?\App\Models\Bid $winner): void
    {
        $title = $auction->property?->title ?? 'your auction';
        $target = \App\Notifications\AccountNotification::target('auction', $auction->public_id);
        $seller = \App\Models\User::find($auction->seller_id);
        if ($winner === null) {
            \App\Notifications\AccountNotification::send($seller, new \App\Notifications\AccountNotification(
                'auction.ended_unsold', 'Auction ended without a sale', "The auction for {$title} ended without a winning bid.", $target,
            ));

            return;
        }
        $price = strtoupper($auction->property?->currency ?? 'UGX').' '.number_format((float) $winner->amount, 2);
        \App\Notifications\AccountNotification::send($seller, new \App\Notifications\AccountNotification(
            'auction.sold', 'Auction ended', "The auction for {$title} ended with a winning bid of {$price}.", $target,
        ));
        \App\Notifications\AccountNotification::send(\App\Models\User::find($winner->user_id), new \App\Notifications\AccountNotification(
            'auction.won', 'You won the auction', "Your bid of {$price} won the auction for {$title}. Open the auction for details.", $target,
        ));
    }
}
