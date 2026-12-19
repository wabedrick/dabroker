<?php

namespace App\Actions\Marketplace;

use App\Models\MarketplaceListingAllowance;
use App\Models\User;
use App\Services\MarketplaceEntitlements;
use Illuminate\Support\Facades\DB;

/** Ends an allowance early. Revoking twice changes nothing. */
final class RevokeListingAllowanceAction
{
    public function __construct(
        private MarketplaceEntitlements $entitlements,
        private RecordAllowanceChangeAction $record,
    ) {}

    public function __invoke(User $administrator, MarketplaceListingAllowance $grant): void
    {
        DB::transaction(function () use ($administrator, $grant): void {
            $this->entitlements->lockOwner($grant->organization_id, $grant->user_id);
            $current = MarketplaceListingAllowance::whereKey($grant->id)->lockForUpdate()->firstOrFail();
            if ($current->revoked_at !== null) {
                return;
            }

            $current->update(['revoked_at' => now()]);
            ($this->record)($administrator, $current, 'marketplace_listing_allowance_revoked',
                ['revoked_at' => null], ['revoked_at' => $current->revoked_at]);
        }, 3);
    }
}
