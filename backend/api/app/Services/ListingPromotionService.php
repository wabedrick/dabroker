<?php

namespace App\Services;

use App\Enums\MarketplaceFeature;
use App\Enums\PropertyStatus;
use App\Models\ListingPromotion;
use App\Models\MarketplaceOffer;
use App\Models\MarketplaceSubscription;
use App\Models\ModerationLog;
use App\Models\Property;
use App\Models\User;
use Carbon\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class ListingPromotionService
{
    public function arrange(\Illuminate\Database\Eloquent\Collection $properties, ?int $viewerId = null): \Illuminate\Database\Eloquent\Collection
    {
        $promotedIds = ListingPromotion::current()->where('placement', 'search')->whereIn('property_id', $properties->modelKeys())
            ->whereHas('property', fn ($q) => $q->whereColumn('properties.owner_id', 'listing_promotions.user_id'))
            ->pluck('property_id')->all();
        $limit = intdiv($properties->count(), 4);
        $sponsored = [];
        $organic = [];
        foreach ($properties as $property) {
            $property->setAttribute('promotion_label', null);
            if (count($sponsored) < $limit && in_array($property->id, $promotedIds, true) && $this->eligible($property)) {
                $property->setAttribute('promotion_label', 'Sponsored');
                $sponsored[] = $property;
                if ($viewerId !== (int) $property->owner_id) {
                    ListingPromotion::current()->where('property_id', $property->id)->where('user_id', $property->owner_id)->increment('impressions');
                }
            } else { $organic[] = $property; }
        }
        $result = [];
        while ($organic || $sponsored) {
            if ($sponsored) $result[] = array_shift($sponsored);
            for ($i = 0; $i < 3 && $organic; $i++) $result[] = array_shift($organic);
        }
        return new \Illuminate\Database\Eloquent\Collection($result);
    }

    public function record(Property $property, string $metric, ?int $viewerId): void
    {
        if (! in_array($metric, ['views', 'enquiries'], true) || $viewerId === (int) $property->owner_id) return;
        $promotion = ListingPromotion::current()->where('property_id', $property->id)->where('user_id', $property->owner_id)->first();
        if ($promotion && $this->eligible($property)) $promotion->increment($metric);
    }

    public function includedBoost(User $user, Property $property, string $key, ?string $start): ListingPromotion
    {
        return DB::transaction(function () use ($user, $property, $key, $start) {
            // Match the publication lock order: listing, then owner.
            $property = Property::whereKey($property->id)->lockForUpdate()->firstOrFail();
            $user = User::whereKey($user->id)->lockForUpdate()->firstOrFail();
            abort_unless((int) $property->owner_id === (int) $user->id, 403);
            $organizationId = $property->property_organization_id;
            if ($organizationId) \App\Models\PropertyOrganization::whereKey($organizationId)->lockForUpdate()->firstOrFail();
            $existing = ListingPromotion::where('user_id', $user->id)->where('idempotency_key', $key)->first();
            if ($existing) {
                abort_unless($existing->subscription_id !== null && (int) $existing->property_id === (int) $property->id &&
                    ($existing->terms['requested_starts_at'] ?? null) === ($start ? Carbon::parse($start)->utc()->toIso8601String() : null),
                    409, 'Idempotency key already used for another request.');
                return $existing;
            }
            abort_unless($property->status === PropertyStatus::Approved && $property->is_available && $user->status === 'active', 409, 'Only approved, available properties can be promoted.');
            app(MarketplaceVerificationService::class)->assertCanPublish($property);
            $market = DB::table('marketplace_countries')->where('active', true)
                ->where(fn ($q) => $q->where('code', strtoupper((string) $property->country))->orWhere('name', $property->country))->first();
            abort_unless($market, 409, 'This market is unavailable.');
            abort_unless(app(MarketplaceRollout::class)->enabled(MarketplaceFeature::PaidPropertyPromotions, $market->code), 409, 'Promotions are not enabled.');
            $subscription = MarketplaceSubscription::where('country_code', $market->code)
                ->when($organizationId, fn ($q) => $q->where('organization_id', $organizationId),
                    fn ($q) => $q->where('user_id', $user->id)->whereNull('organization_id'))
                ->entitled()->where('ends_at', '>', now())->latest('id')->first();
            abort_unless($subscription, 409, 'An eligible subscription is required.');
            $allowance = (int) ($subscription->terms['monthly_boosts'] ?? 0);
            $month = now('UTC')->startOfMonth();
            $used = ListingPromotion::where('country_code', $market->code)->whereNotNull('subscription_id')->whereDate('allowance_month', $month)
                ->when($organizationId, fn ($q) => $q->whereHas('subscription', fn ($s) => $s->where('organization_id', $organizationId)),
                    fn ($q) => $q->where('user_id', $user->id)->whereHas('subscription', fn ($s) => $s->whereNull('organization_id')))->count();
            abort_if($used >= $allowance, 409, 'The included boost allowance has been used.');
            $package = MarketplaceOffer::where('country_code', $market->code)->where('code', 'quick-boost')
                ->where('kind', 'property_promotion')->where('active', true)->firstOrFail();
            abort_unless(($package->terms['placement'] ?? null) === 'search', 409, 'The standard search boost package is unavailable.');
            $starts = $start ? Carbon::parse($start)->utc() : now();
            $ends = $starts->copy()->addDays((int) $package->terms['duration_days']);
            abort_if($starts->lt(now()->subSeconds(5)) || $starts->gte($month->copy()->addMonth()) || $ends->gt($subscription->ends_at),
                422, 'Schedule the boost in the current allowance month and within the subscription period.');
            abort_if(ListingPromotion::funded()->where('property_id', $property->id)->where('starts_at', '<', $ends)->where('ends_at', '>', $starts)->exists(),
                409, 'A promotion already covers these dates.');
            $promotion = ListingPromotion::create([
                'user_id' => $user->id, 'property_id' => $property->id, 'subscription_id' => $subscription->id,
                'idempotency_key' => $key, 'country_code' => $market->code, 'package_code' => $package->code,
                'placement' => $package->terms['placement'], 'terms' => [...$package->terms, 'requested_starts_at' => $start ? $starts->toIso8601String() : null],
                'allowance_month' => $month, 'starts_at' => $starts, 'ends_at' => $ends,
            ]);
            ModerationLog::create(['moderatable_type' => ListingPromotion::class, 'moderatable_id' => $promotion->id,
                'performed_by' => $user->id, 'action' => 'included_boost_reserved',
                'meta' => ['promotion' => $promotion->public_id, 'subscription' => $subscription->public_id]]);
            return $promotion;
        }, 3);
    }

    public function eligible(Property $property): bool
    {
        if ($property->status !== PropertyStatus::Approved || ! $property->is_available) return false;
        if (! DB::table('marketplace_countries')->where('active', true)->where(fn ($q) =>
            $q->where('code', strtoupper((string) $property->country))->orWhere('name', $property->country))->exists()) return false;
        try {
            $owner = User::find($property->owner_id);
            if (! $owner || $owner->status !== 'active') return false;
            app(MarketplaceVerificationService::class)->assertCanPublish($property);
            return true;
        } catch (ValidationException $exception) { return false; }
    }
}
