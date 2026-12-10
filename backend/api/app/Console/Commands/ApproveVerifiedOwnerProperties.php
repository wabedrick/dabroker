<?php

namespace App\Console\Commands;

use App\Enums\PropertyStatus;
use App\Models\Property;
use App\Services\MarketplaceVerificationService;
use App\Services\PropertyPublication;
use Illuminate\Console\Command;

class ApproveVerifiedOwnerProperties extends Command
{
    protected $signature = 'properties:approve-verified-owners {--dry-run : Show eligible candidates without publishing}';

    protected $description = 'Publish pending properties of already verified owners, respecting owner allowances and organization authorization';

    public function handle(MarketplaceVerificationService $verification, PropertyPublication $publication): int
    {
        $approved = 0;
        $candidates = 0;
        Property::where('status', PropertyStatus::Pending)->with('owner')->orderBy('id')->chunkById(100,
            function ($properties) use ($verification, $publication, &$candidates, &$approved): void {
                foreach ($properties as $property) {
                    if (! $verification->propertyOwnerApproval($property->owner)) {
                        continue;
                    }
                    $candidates++;
                    if (! $this->option('dry-run') && $publication->approvePending($property, deferLimit: true)) {
                        $approved++;
                    }
                }
            });
        if ($this->option('dry-run')) {
            $this->info("{$candidates} pending properties belong to verified owners. No changes made; publishing also checks listing allowances and organization authorization.");
        } else {
            $this->info("Approved {$approved} properties from {$candidates} verified-owner candidates.");
        }

        return self::SUCCESS;
    }
}
