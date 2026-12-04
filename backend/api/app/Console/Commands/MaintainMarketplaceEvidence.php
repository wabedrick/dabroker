<?php

namespace App\Console\Commands;

use App\Models\MarketplaceEvidence;
use App\Models\MarketplaceVerification;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Facades\Log;

class MaintainMarketplaceEvidence extends Command
{
    protected $signature = 'marketplace:maintain-evidence';

    protected $description = 'Expire marketplace verification decisions and remove evidence past its retention period';

    public function handle(): int
    {
        $validFrom = now()->subDays(max(1, (int) config('marketplace.valid_days')));
        $retainFrom = MarketplaceVerification::evidenceRetentionCutoff();
        MarketplaceVerification::where('status', 'approved')->where('reviewed_at', '<=', $validFrom)
            ->update(['status' => 'expired']);
        MarketplaceVerification::whereIn('status', ['pending', 'under_review'])->where('created_at', '<=', $retainFrom)
            ->update(['status' => 'expired']);

        $expiredCases = MarketplaceVerification::whereIn('status', ['expired', 'rejected', 'suspended', 'approved'])
            ->where('created_at', '<=', $retainFrom)->select('id');
        $failed = false;
        MarketplaceEvidence::whereIn('verification_id', $expiredCases)->chunkById(50, function ($documents) use (&$failed): void {
            foreach ($documents as $document) {
                try {
                    $disk = Storage::disk($document->disk);
                    if ($disk->delete($document->path)) {
                        $document->delete();
                    } else {
                        $failed = true;
                        Log::warning('Evidence deletion failed', ['document_id' => $document->public_id]);
                    }
                } catch (\Throwable $error) {
                    $failed = true;
                    Log::warning('Evidence deletion failed', [
                        'document_id' => $document->public_id, 'error_type' => $error::class,
                    ]);
                }
            }
        });

        return $failed ? self::FAILURE : self::SUCCESS;
    }
}
