<?php

namespace App\Services;

use App\Models\MarketplaceListingAllowance;
use App\Models\MarketplaceOffer;
use App\Models\PropertyOrganization;
use App\Models\User;

class MarketplaceEntitlements
{
    public function lockOwner(?int $organizationId, ?int $userId): void
    {
        if ($organizationId !== null) {
            PropertyOrganization::whereKey($organizationId)->lockForUpdate()->firstOrFail();
        } else {
            User::whereKey($userId)->lockForUpdate()->firstOrFail();
        }
    }

    public function listingLimit(string $country, ?int $organizationId, ?int $userId): ?int
    {
        $plan = MarketplaceOffer::where('country_code', $country)
            ->where('code', 'free-owner')->where('kind', 'owner_plan')->where('active', true)->first();
        if (! $plan) {
            return null;
        }

        $now = now();
        $temporaryLimit = MarketplaceListingAllowance::where('country_code', $country)
            ->whereNull('revoked_at')->where('starts_at', '<=', $now)->where('ends_at', '>', $now)
            ->when($organizationId !== null,
                fn ($query) => $query->where('organization_id', $organizationId),
                fn ($query) => $query->where('user_id', $userId),
            )->max('listing_limit');

        return max((int) $plan->terms['active_listings'], (int) $temporaryLimit);
    }
}
