<?php

namespace App\Services;

use App\Enums\MarketplaceFeature;
use App\Models\ListingPromotion;
use App\Models\MarketplaceOffer;
use App\Models\MarketplaceSubscription;
use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Models\User;
use Illuminate\Support\Facades\DB;

class OwnerSubscriptionOverview
{
    public function forOwner(User $user, string $country, ?PropertyOrganization $organization): array
    {
        $market = DB::table('marketplace_countries')->where('code', $country)->where('active', true)
            ->first(['code', 'name', 'currency', 'currency_symbol', 'currency_decimals']);
        abort_unless($market, 404);
        $history = MarketplaceSubscription::where('country_code', $country)
            ->when($organization, fn ($q) => $q->where('organization_id', $organization->id),
                fn ($q) => $q->where('user_id', $user->id)->whereNull('organization_id'));
        $current = (clone $history)->entitled()->orderByDesc('ends_at')->first();
        $next = (clone $history)->where('status', 'active')->where('starts_at', '>', now())->orderBy('starts_at')->first();
        $free = MarketplaceOffer::where('country_code', $country)->where('kind', 'owner_plan')
            ->where('code', 'free-owner')->where('active', true)->first();
        $entitlements = app(MarketplaceEntitlements::class);
        $limit = $entitlements->listingLimit($country, $organization?->id, $user->id);
        $used = Property::approved()->where('is_available', true)
            ->where(fn ($q) => $q->where('country', $country)->orWhere('country', $market->name))
            ->when($organization, fn ($q) => $q->where('property_organization_id', $organization->id),
                fn ($q) => $q->where('owner_id', $user->id)->whereNull('property_organization_id'))->count();
        $month = now('UTC')->startOfMonth();
        // Match the boost reservation service: scheduled reservations consume quota too.
        $boostsUsed = ListingPromotion::where('country_code', $country)->whereNotNull('subscription_id')
            ->whereDate('allowance_month', $month)
            ->when($organization,
                fn ($q) => $q->whereHas('subscription', fn ($s) => $s->where('organization_id', $organization->id)),
                fn ($q) => $q->where('user_id', $user->id)->whereHas('subscription', fn ($s) => $s->whereNull('organization_id')))->count();
        // During grace, listing access continues but no new included boost can be reserved.
        $boostSubscription = (clone $history)->entitled()->where('ends_at', '>', now())->latest('id')->first();
        $boostAllowance = (int) ($boostSubscription?->terms['monthly_boosts'] ?? 0);
        $rollout = app(MarketplaceRollout::class);

        return [
            'country' => $market,
            'organization' => $organization?->only(['public_id', 'legal_name']),
            'current_plan' => [
                'code' => $current?->plan_code ?? $free?->code,
                'name' => $current?->plan_name ?? $free?->name ?? 'No plan configured',
                'status' => $current ? ($current->ends_at->lte(now()) ? 'grace' : $current->status) : ($free ? 'free' : 'unconfigured'),
                'public_id' => $current?->public_id,
                'ends_at' => $current?->ends_at?->toIso8601String(),
                'access_until' => $current?->grace_ends_at?->toIso8601String(),
                'cancelled_at' => $current?->cancelled_at?->toIso8601String(),
                'priority_search' => $current !== null && $current->plan_code !== 'free-owner',
            ],
            'next_plan' => $next ? ['name' => $next->plan_name, 'starts_at' => $next->starts_at->toIso8601String()] : null,
            'listings' => ['used' => $used, 'limit' => $limit, 'remaining' => $limit === null ? null : max(0, $limit - $used),
                'over_limit' => $limit !== null && $used > $limit,
                'enforced' => $rollout->enabled(MarketplaceFeature::SubscriptionEnforcement, $country)],
            'boosts' => ['allowance' => $boostAllowance, 'used' => $boostsUsed, 'remaining' => max(0, $boostAllowance - $boostsUsed),
                'enabled' => $rollout->enabled(MarketplaceFeature::IncludedPropertyBoosts, $country),
                'resets_at' => $month->copy()->addMonth()->toIso8601String()],
            'available_features' => OwnerPlanBenefits::available(['features' => $entitlements->features($country, $organization?->id, $user->id)], null),
            'checkout_available' => false,
            'purchases_enabled' => $rollout->enabled(MarketplaceFeature::SubscriptionPurchases, $country),
        ];
    }
}
