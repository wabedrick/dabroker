<?php

namespace App\Console\Commands;

use App\Events\AuctionUpdated;
use App\Models\Auction;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;

class CloseEndedAuctions extends Command
{
    /**
     * The name and signature of the console command.
     *
     * @var string
     */
    protected $signature = 'auction:close';

    /**
     * The console command description.
     *
     * @var string
     */
    protected $description = 'Activate due auctions and close ended auctions';

    /**
     * Execute the console command.
     */
    public function handle(): int
    {
        $now = now();
        Auction::query()->where('status', 'scheduled')
            ->whereHas('property', fn ($query) => $query->approved()->where('is_available', true))
            ->where('start_time', '<=', $now)->where('end_time', '>', $now)
            ->update(['status' => 'active']);

        Auction::query()->whereIn('status', ['scheduled', 'active'])
            ->where('end_time', '<=', $now)
            ->chunkById(100, function ($auctions) use ($now): void {
                foreach ($auctions as $candidate) {
                    DB::transaction(function () use ($candidate, $now): void {
                        $auction = Auction::query()->lockForUpdate()->find($candidate->id);
                        if (! $auction || ! in_array($auction->status, ['scheduled', 'active'], true) || $auction->end_time > $now) {
                            return;
                        }

                        $highestBid = $auction->bids()->orderByDesc('amount')->orderBy('id')->first();
                        $sold = $highestBid && ($auction->reserve_price === null || $highestBid->amount >= $auction->reserve_price);
                        $auction->update([
                            'status' => $sold ? 'completed' : 'unsold',
                            'winning_bid_id' => $sold ? $highestBid->id : null,
                        ]);

                        broadcast(new AuctionUpdated($auction));
                    }, 3);
                }
            });

        return self::SUCCESS;
    }
}
