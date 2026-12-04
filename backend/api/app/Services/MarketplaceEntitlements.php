<?php

namespace App\Services;

use App\Models\MarketplaceListingAllowance;
use App\Models\MarketplaceOffer;
use App\Models\MarketplaceSubscription;
use App\Models\PropertyOrganization;
use App\Models\User;

class MarketplaceEntitlements
{
    public function organizationStaffLimit(int $organizationId): ?int
    {
        $markets = MarketplaceSubscription::where('organization_id', $organizationId)->distinct()->pluck('country_code')
            ->filter(fn ($country) => app(MarketplaceRollout::class)->enabled(\App\Enums\MarketplaceFeature::SubscriptionEnforcement, $country));
        // Existing free-growth organizations are not silently enrolled in monetization.
        if ($markets->isEmpty()) return null;
        return (int) MarketplaceSubscription::where('organization_id', $organizationId)->whereIn('country_code', $markets)
            ->entitled()->get()->max(fn ($subscription) => (int) ($subscription->terms['staff_accounts'] ?? 0));
    }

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

        $now = now();
        $temporaryLimit = MarketplaceListingAllowance::where('country_code', $country)
            ->whereNull('revoked_at')->where('starts_at', '<=', $now)->where('ends_at', '>', $now)
            ->when($organizationId !== null,
                fn ($query) => $query->where('organization_id', $organizationId),
                fn ($query) => $query->where('user_id', $userId),
            )->max('listing_limit');

        $subscriptionLimit = MarketplaceSubscription::where('country_code', $country)->entitled()
            ->when($organizationId !== null, fn ($q) => $q->where('organization_id', $organizationId),
                fn ($q) => $q->where('user_id', $userId)->whereNull('organization_id'))
            ->get()->max(fn ($subscription) => (int) ($subscription->terms['active_listings'] ?? 0));

        if (! $plan && $temporaryLimit === null && $subscriptionLimit === null) return null;
        return max((int) ($plan?->terms['active_listings'] ?? 0), (int) $temporaryLimit, (int) $subscriptionLimit);
    }

    public function hasFeature(string $country, int $userId, string $feature): bool
    {
        $terms = MarketplaceSubscription::where('user_id', $userId)->where('country_code', $country)
            ->whereNull('organization_id')->entitled()->pluck('terms');
        $free = MarketplaceOffer::where('country_code', $country)->where('code', 'free-owner')->where('active', true)->first();
        if ($free) $terms->push($free->terms);
        return $terms->contains(fn ($term) => in_array($feature, $term['features'] ?? [], true));
    }
}
