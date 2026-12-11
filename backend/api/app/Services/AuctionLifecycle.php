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
            } elseif ($auction->status === 'scheduled' && $auction->start_time <= now()
                && $auction->property?->status === \App\Enums\PropertyStatus::Approved && $auction->property->is_available) {
                $auction->update(['status' => 'active']);
                $this->broadcast(new AuctionUpdated($auction));
            }

            return $auction;
        }, 3);
    }
}
