<?php

namespace Tests\Feature;

use App\Models\ListingPromotion;
use App\Models\MarketplaceFeatureFlag;
use App\Models\MarketplaceSubscription;
use App\Models\Property;
use App\Models\User;
use Database\Seeders\UgandaMarketplaceSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class PropertySearchPriorityTest extends TestCase
{
    use RefreshDatabase;
    use \Tests\Concerns\VerifiesPropertyOwners;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(UgandaMarketplaceSeeder::class);
        \Illuminate\Support\Facades\DB::table('marketplace_countries')->insert([
            'code' => 'KE', 'name' => 'Kenya', 'currency' => 'KES', 'currency_symbol' => 'KES', 'currency_decimals' => 2,
            'active' => true, 'created_at' => now(), 'updated_at' => now(),
        ]);
    }

    private function owner(): User
    {
        $user = User::factory()->create();
        $this->verifyPropertyOwner($user);

        return $user;
    }

    private function subscription(User $user, array $changes = []): MarketplaceSubscription
    {
        return MarketplaceSubscription::create(array_replace([
            'user_id' => $user->id, 'country_code' => 'UG', 'plan_code' => 'owner-plus', 'plan_name' => 'Owner Plus',
            'currency' => 'UGX', 'price_minor' => 10000, 'terms' => ['monthly_boosts' => 2], 'status' => 'active',
            'starts_at' => now()->subDay(), 'ends_at' => now()->addMonth(), 'grace_ends_at' => now()->addMonth()->addDays(3),
        ], $changes));
    }

    private function property(User $user, array $changes = []): Property
    {
        return Property::factory()->create(array_replace([
            'owner_id' => $user->id, 'title' => 'Kampala apartment', 'country' => 'Uganda', 'city' => 'Kampala',
            'status' => 'approved', 'is_available' => true, 'type' => 'apartment', 'category' => 'rent', 'price' => 100000, 'currency' => 'UGX',
        ], $changes));
    }

    private function promote(Property $property, string $placement = 'search'): ListingPromotion
    {
        return ListingPromotion::create([
            'user_id' => $property->owner_id, 'property_id' => $property->id, 'country_code' => 'UG',
            'package_code' => 'quick-boost', 'placement' => $placement, 'terms' => ['duration_days' => 1],
            'idempotency_key' => (string) Str::uuid(), 'allowance_month' => now()->startOfMonth(),
            'starts_at' => now()->subMinute(), 'ends_at' => now()->addDay(),
        ]);
    }

    public function test_priorities_apply_globally_before_pagination_and_keyword_search(): void
    {
        $promoted = $this->property($this->owner(), ['published_at' => now()->subYears(2)]);
        $this->promote($promoted);
        $subscriber = $this->owner();
        $this->subscription($subscriber);
        $priority = $this->property($subscriber, ['published_at' => now()->subYear()]);
        $organic = $this->owner();
        for ($index = 0; $index < 18; $index++) {
            $this->property($organic);
        }
        foreach (['', '&q=Kampala'] as $keyword) {
            $first = $this->getJson('/api/v1/properties?type=apartment&category=rent&city=Kampala&per_page=1'.$keyword)->assertOk();
            $first->assertJsonPath('data.0.id', $promoted->public_id)->assertJsonPath('data.0.metadata.promotion_label', 'Sponsored');
            $this->getJson('/api/v1/properties?type=apartment&category=rent&city=Kampala&per_page=1&page=2'.$keyword)
                ->assertOk()->assertJsonPath('data.0.id', $priority->public_id)->assertJsonPath('data.0.metadata.subscription_priority', true);
        }
    }

    public function test_category_type_budget_location_and_availability_are_never_overridden(): void
    {
        $paid = $this->owner();
        $this->subscription($paid);
        foreach ([['category' => 'sale'], ['type' => 'land'], ['city' => 'Gulu'], ['price' => 9000000], ['status' => 'pending'], ['is_available' => false]] as $change) {
            $property = $this->property($paid, $change);
            $this->promote($property);
        }
        $matched = $this->property($this->owner(), ['metadata' => ['subscription_priority' => true, 'promotion_label' => 'Sponsored']]);
        $this->getJson('/api/v1/properties?type=apartment&category=rent&city=Kampala&price_max=200000')
            ->assertOk()->assertJsonCount(1, 'data')->assertJsonPath('data.0.id', $matched->public_id)
            ->assertJsonPath('data.0.metadata.subscription_priority', false)->assertJsonPath('data.0.metadata.promotion_label', null);
    }

    public function test_explicit_price_and_distance_sorts_are_respected(): void
    {
        $paid = $this->owner();
        $this->subscription($paid);
        $expensive = $this->property($paid, ['price' => 900000, 'latitude' => 0.35, 'longitude' => 32.6]);
        $this->promote($expensive);
        $cheap = $this->property($this->owner(), ['price' => 10000, 'latitude' => 0.3136, 'longitude' => 32.5811]);
        $this->getJson('/api/v1/properties?sort=price_asc&per_page=1')->assertOk()->assertJsonPath('data.0.id', $cheap->public_id);
        $this->getJson('/api/v1/properties?sort=price_desc&per_page=1')->assertOk()->assertJsonPath('data.0.id', $expensive->public_id);
        $this->getJson('/api/v1/properties?sort=nearest&lat=0.3136&lng=32.5811&radius_km=20&per_page=1')
            ->assertOk()->assertJsonPath('data.0.id', $cheap->public_id);
    }

    public function test_only_current_entitlements_in_the_correct_market_and_scope_grant_priority(): void
    {
        foreach ([['status' => 'pending'], ['status' => 'refunded'], ['status' => 'expired'],
            ['starts_at' => now()->addDay()], ['grace_ends_at' => now()->subSecond()], ['country_code' => 'KE'], ['plan_code' => 'free-owner']] as $changes) {
            $owner = $this->owner();
            $this->subscription($owner, $changes);
            $property = $this->property($owner);
            $this->getJson('/api/v1/properties?q='.$property->public_id)->assertOk()->assertJsonPath('data.0.metadata.subscription_priority', false);
        }
        $owner = $this->owner();
        $this->subscription($owner, ['status' => 'trialing']);
        $property = $this->property($owner);
        $this->getJson('/api/v1/properties?q='.$property->public_id)->assertOk()->assertJsonPath('data.0.metadata.subscription_priority', true);
        $owner->update(['status' => 'suspended']);
        $this->getJson('/api/v1/properties?q='.$property->public_id)->assertOk()->assertJsonPath('data.0.metadata.subscription_priority', false);
    }

    public function test_included_boosts_have_a_real_catalogue_without_enabling_new_paid_purchases(): void
    {
        $owner = $this->owner();
        $this->subscription($owner);
        $property = $this->property($owner);
        $url = '/api/v1/marketplace/properties/'.$property->public_id;
        $this->actingAs($owner, 'sanctum')->getJson($url.'/promotion-catalog')->assertOk()
            ->assertJsonPath('data.included_boost.can_reserve', true)->assertJsonPath('data.included_boost.remaining', 2)
            ->assertJsonPath('data.sandbox_checkout_available', false);
        $key = (string) Str::uuid();
        $this->postJson($url.'/included-boost', ['idempotency_key' => $key])->assertCreated();
        $this->postJson($url.'/included-boost', ['idempotency_key' => $key])->assertOk();
        $this->getJson($url.'/promotion-catalog')->assertJsonPath('data.included_boost.remaining', 1);
        $this->assertDatabaseCount('marketplace_payment_intents', 0);
        MarketplaceFeatureFlag::create(['scope' => 'UG', 'feature' => 'included_property_boosts', 'enabled' => false]);
        $this->getJson($url.'/promotion-catalog')->assertJsonPath('data.included_boost.can_reserve', false);
        $this->postJson($url.'/included-boost', ['idempotency_key' => (string) Str::uuid()])->assertConflict();
        $this->actingAs($this->owner(), 'sanctum')->getJson($url.'/promotion-catalog')->assertForbidden();
    }

    public function test_personal_and_organization_priority_do_not_leak_into_other_scopes(): void
    {
        $owner = $this->owner();
        $this->subscription($owner);
        $organization = \App\Models\PropertyOrganization::create(['representative_id' => $owner->id, 'legal_name' => 'Demo owner organization']);
        $property = $this->property($owner, ['property_organization_id' => $organization->id]);
        $this->getJson('/api/v1/properties?q='.$property->public_id)->assertOk()->assertJsonPath('data.0.metadata.subscription_priority', false);
        $this->subscription($owner, ['organization_id' => $organization->id]);
        $this->getJson('/api/v1/properties?q='.$property->public_id)->assertOk()->assertJsonPath('data.0.metadata.subscription_priority', true);
        $outsider = $this->property($this->owner());
        $this->getJson('/api/v1/properties?q='.$outsider->public_id)->assertOk()->assertJsonPath('data.0.metadata.subscription_priority', false);
    }

    public function test_campaign_expiry_restores_default_order_without_a_scheduler(): void
    {
        $owner = $this->owner();
        $promoted = $this->property($owner, ['published_at' => now()->subYear()]);
        $campaign = $this->promote($promoted);
        $organic = $this->property($owner);
        $this->getJson('/api/v1/properties?per_page=1')->assertOk()->assertJsonPath('data.0.id', $promoted->public_id);
        $campaign->update(['ends_at' => now()->subSecond()]);
        $this->getJson('/api/v1/properties?per_page=1')->assertOk()->assertJsonPath('data.0.id', $organic->public_id)
            ->assertJsonPath('data.0.metadata.promotion_label', null);
    }

    public function test_featured_placement_finds_eligible_campaigns_beyond_the_first_candidate_batch(): void
    {
        $valid = $this->property($this->owner(), ['published_at' => now()->subYears(2)]);
        $this->promote($valid, 'featured');
        $invalid = $this->owner();
        $invalid->latestOwnerIdentity()->first()->update(['status' => 'rejected']);
        for ($index = 0; $index < 12; $index++) {
            $this->promote($this->property($invalid), 'featured');
        }
        $this->getJson('/api/v1/properties/promoted?placement=featured&type=apartment&category=rent&city=Kampala')
            ->assertOk()->assertJsonCount(1, 'data')->assertJsonPath('data.0.id', $valid->public_id)
            ->assertJsonPath('data.0.metadata.promotion_label', 'Featured');
        $this->getJson('/api/v1/properties/promoted?placement=featured&type=house')->assertOk()->assertJsonCount(0, 'data');
    }
}
