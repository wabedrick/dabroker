<?php

namespace App\Console\Commands;

use Illuminate\Console\Command;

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
        app(\App\Services\AuctionLifecycle::class)->refreshDue();

        return self::SUCCESS;
    }
}
