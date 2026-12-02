<?php

namespace App\Services;

use App\Enums\MarketplaceFeature;
use App\Models\Property;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class OwnerListingLimit
{
    public function __construct(private readonly MarketplaceRollout $rollout, private readonly MarketplaceEntitlements $entitlements) {}

    public function assertCanPublish(Property $property, bool $alreadyActive = false): void
    {
        if ($alreadyActive || ! $property->is_available) {
            return;
        }

        // The caller holds the property lock. Serialize all publications for the same owner.
        $organization = $property->property_organization_id;
        $this->entitlements->lockOwner($organization, $property->owner_id);

        $market = DB::table('marketplace_countries')->where('active', true)
            ->where(fn ($query) => $query->where('code', strtoupper((string) $property->country))->orWhere('name', $property->country))
            ->first();
        if (! $market || ! $this->rollout->enabled(MarketplaceFeature::SubscriptionEnforcement, $market->code)) {
            return;
        }

        $limit = $this->entitlements->listingLimit($market->code, $organization, $property->owner_id);
        if ($limit === null) {
            return;
        }

        $count = Property::query()->approved()->whereKeyNot($property->id)->where('is_available', true)
            ->where(fn ($query) => $query->where('country', $market->code)->orWhere('country', $market->name))
            ->when($organization,
                fn ($query) => $query->where('property_organization_id', $organization),
                fn ($query) => $query->whereNull('property_organization_id')->where('owner_id', $property->owner_id),
            )->count();

        if ($count >= $limit) {
            throw ValidationException::withMessages(['listing_limit' => 'The owner has reached the active listing limit for this market.']);
        }
    }
}
