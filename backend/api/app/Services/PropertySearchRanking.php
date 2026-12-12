<?php

namespace App\Services;

use App\Models\MarketplaceSubscription;
use App\Models\User;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Facades\DB;

class PropertySearchRanking
{
    /** Apply priority before pagination, after all matching filters. */
    public function apply(Builder $query, bool $prioritize): void
    {
        $subscription = MarketplaceSubscription::query()->entitled()->where('plan_code', '!=', 'free-owner')
            ->where(function ($scope) {
                $scope->where(fn ($personal) => $personal->whereNull('marketplace_subscriptions.organization_id')
                    ->whereNull('properties.property_organization_id')->whereColumn('marketplace_subscriptions.user_id', 'properties.owner_id'))
                    ->orWhere(fn ($organization) => $organization->whereNotNull('properties.property_organization_id')
                        ->whereColumn('marketplace_subscriptions.organization_id', 'properties.property_organization_id'));
            })
            ->whereExists(DB::table('marketplace_countries')->selectRaw('1')->where('active', true)
                ->whereColumn('marketplace_countries.code', 'marketplace_subscriptions.country_code')
                ->where(fn ($country) => $country->whereRaw('UPPER(TRIM(properties.country)) = marketplace_countries.code')
                    ->orWhereRaw('LOWER(TRIM(properties.country)) = LOWER(marketplace_countries.name)')))
            ->whereExists(User::query()->selectRaw('1')->whereColumn('users.id', 'properties.owner_id')
                ->where('status', 'active')->whereNotNull('email')->whereNotNull('email_verified_at'));

        $promoted = [];
        if ($prioritize) {
            // Only inspect matching, currently funded search campaigns, not organic inventory.
            (clone $query)->reorder()->whereHas('promotions', fn ($promotion) => $promotion->current()->where('placement', 'search'))
                ->with(['owner.roles', 'owner.latestOwnerIdentity', 'propertyOrganization'])
                ->chunkById(100, function ($properties) use (&$promoted): void {
                    foreach ($properties as $property) {
                        if (app(ListingPromotionService::class)->eligible($property)) {
                            $promoted[] = (int) $property->id;
                        }
                    }
                }, 'properties.id', 'id');
        }
        if ($query->getQuery()->columns === null) {
            $query->select('properties.*');
        }
        $query->selectSub($subscription->selectRaw('1')->limit(1), 'subscription_priority');
        // IDs originate from database models; integer literals avoid parameter-count limits.
        $expression = $promoted ? 'CASE WHEN properties.id IN ('.implode(',', $promoted).') THEN 1 ELSE 0 END' : '0';
        $query->selectRaw($expression.' AS search_promotion_priority');
        if ($prioritize) {
            $query->orderByDesc('search_promotion_priority')->orderByDesc('subscription_priority');
        }
    }
}
