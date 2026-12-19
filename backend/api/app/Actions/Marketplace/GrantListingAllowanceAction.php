<?php

namespace App\Actions\Marketplace;

use App\Models\MarketplaceListingAllowance;
use App\Models\User;
use App\Services\MarketplaceEntitlements;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\DB;

/** Gives a user or organization a temporary higher listing limit in one market. */
final class GrantListingAllowanceAction
{
    public function __construct(
        private MarketplaceEntitlements $entitlements,
        private RecordAllowanceChangeAction $record,
    ) {}

    /** @param  array{country_code: string, user_id?: ?int, organization_id?: ?int, listing_limit: int, starts_at: string, ends_at: string}  $data */
    public function __invoke(User $administrator, array $data): MarketplaceListingAllowance
    {
        $data['country_code'] = strtoupper($data['country_code']);
        foreach (['starts_at', 'ends_at'] as $boundary) {
            $data[$boundary] = Carbon::parse($data[$boundary])->setTimezone(config('app.timezone'));
        }

        return DB::transaction(function () use ($administrator, $data): MarketplaceListingAllowance {
            $this->entitlements->lockOwner($data['organization_id'] ?? null, $data['user_id'] ?? null);
            $grant = MarketplaceListingAllowance::create($data);
            ($this->record)($administrator, $grant, 'marketplace_listing_allowance_granted', [], $data);

            return $grant;
        }, 3);
    }
}
