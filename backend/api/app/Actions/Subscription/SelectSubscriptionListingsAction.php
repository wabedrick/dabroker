<?php

namespace App\Actions\Subscription;

use App\Models\Auction;
use App\Models\ModerationLog;
use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Models\User;
use App\Services\MarketplaceEntitlements;
use App\Services\MarketplaceVerificationService;
use Illuminate\Support\Facades\DB;

/**
 * Publishes exactly the chosen listings in one market, up to the plan's
 * listing limit, and hides the subscriber's other listings there.
 */
final class SelectSubscriptionListingsAction
{
    public function __construct(
        private MarketplaceEntitlements $entitlements,
        private MarketplaceVerificationService $verification,
    ) {}

    /** @param  list<string>  $properties  public ids of the listings to publish */
    public function __invoke(User $subscriber, ?PropertyOrganization $organization, string $country, array $properties): void
    {
        DB::transaction(function () use ($subscriber, $organization, $country, $properties): void {
            $user = User::whereKey($subscriber->id)->lockForUpdate()->firstOrFail();
            if ($organization) {
                PropertyOrganization::whereKey($organization->id)->lockForUpdate()->firstOrFail();
            }
            $market = DB::table('marketplace_countries')->where('code', strtoupper($country))->where('active', true)->first();
            abort_unless($market, 404);
            $limit = $this->entitlements->listingLimit($market->code, $organization?->id, $user->id);
            abort_unless($limit !== null && count($properties) <= $limit, 422, 'Select no more than the current plan listing limit.');
            $listings = Property::subscribableInMarket($market, $organization, $user->id)->lockForUpdate()->get();
            $selected = $listings->whereIn('public_id', $properties);
            abort_unless($selected->count() === count($properties), 403, 'Choose only your approved personal listings in this market.');
            foreach ($selected as $property) {
                $this->verification->assertCanPublish($property);
            }
            $hidden = $listings->whereNotIn('public_id', $properties)->where('is_available', true);
            abort_if(Auction::running()->whereIn('property_id', $hidden->pluck('id'))->exists(), 409,
                'A listing with a live auction must stay selected until the auction ends.');
            foreach ($listings as $property) {
                $property->update(['is_available' => in_array($property->public_id, $properties, true)]);
            }
            ModerationLog::create(['moderatable_type' => User::class, 'moderatable_id' => $user->id,
                'performed_by' => $user->id, 'action' => 'subscription_listings_selected',
                'meta' => ['country' => $market->code, 'organization' => $organization?->public_id, 'properties' => $properties, 'limit' => $limit]]);
        }, 3);
    }
}
