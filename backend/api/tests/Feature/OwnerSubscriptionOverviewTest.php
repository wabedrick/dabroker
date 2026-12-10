<?php

namespace Tests\Feature;

use App\Models\ListingPromotion;
use App\Models\MarketplaceFeatureFlag;
use App\Models\MarketplaceSubscription;
use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Models\User;
use Database\Seeders\UgandaMarketplaceSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class OwnerSubscriptionOverviewTest extends TestCase
{
    use RefreshDatabase;

    private const PATH = '/api/v1/marketplace/subscriptions/overview?country=UG';

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(UgandaMarketplaceSeeder::class);
        $this->travelTo(now()->setDate(2026, 12, 10)->setTime(12, 0));
    }

    private function subscription(User $owner, array $extra = []): MarketplaceSubscription
    {
        return MarketplaceSubscription::create([
            'user_id' => $owner->id, 'country_code' => 'UG', 'plan_code' => 'professional-landlord',
            'plan_name' => 'Professional Landlord', 'currency' => 'UGX', 'price_minor' => 25000,
            'status' => 'active', 'terms' => ['active_listings' => 30, 'monthly_boosts' => 5, 'features' => ['financial_reports']],
            'starts_at' => now()->subDay(), 'ends_at' => now()->addDays(10), 'grace_ends_at' => now()->addDays(13),
            ...$extra,
        ]);
    }

    public function test_free_overview_counts_only_approved_available_personal_listings_in_this_market(): void
    {
        $owner = User::factory()->create();
        Property::factory()->create(['owner_id' => $owner->id, 'country' => 'Uganda', 'status' => 'approved', 'is_available' => true]);
        Property::factory()->create(['owner_id' => $owner->id, 'country' => 'UG', 'status' => 'pending', 'is_available' => true]);
        Property::factory()->create(['owner_id' => $owner->id, 'country' => 'UG', 'status' => 'approved', 'is_available' => false]);
        Property::factory()->create(['owner_id' => $owner->id, 'country' => 'Kenya', 'status' => 'approved', 'is_available' => true]);
        Property::factory()->create(['country' => 'Uganda', 'status' => 'approved', 'is_available' => true]);
        $this->actingAs($owner)->getJson(self::PATH)->assertOk()
            ->assertJsonPath('data.current_plan.status', 'free')->assertJsonPath('data.current_plan.name', 'Free Owner')
            ->assertJsonPath('data.listings.used', 1)->assertJsonPath('data.listings.limit', 3)
            ->assertJsonPath('data.listings.remaining', 2)->assertJsonPath('data.listings.enforced', false)
            ->assertJsonPath('data.boosts.remaining', 0)->assertJsonPath('data.checkout_available', false)
            ->assertJsonPath('data.purchases_enabled', false)->assertJsonMissingPath('data.user_id')
            ->assertHeader('Cache-Control', 'no-store, private');
        $this->assertDatabaseCount('marketplace_subscriptions', 0);
    }

    public function test_legacy_higher_plans_include_statistics_without_rewriting_financial_snapshots(): void
    {
        foreach (['professional-landlord', 'enterprise'] as $code) {
            $owner = User::factory()->create();
            $sub = $this->subscription($owner, ['plan_code' => $code]);
            $before = $sub->fresh()->getAttributes();
            $this->actingAs($owner)->getJson(self::PATH)->assertOk()
                ->assertJsonPath('data.available_features', ['basic_statistics', 'advanced_statistics'])
                ->assertJsonPath('data.listings.limit', 30);
            $this->getJson('/api/v1/owner/statistics?country=UG')->assertOk();
            $this->assertTrue(app(\App\Services\MarketplaceEntitlements::class)->hasFeature('UG', $owner->id, 'financial_reports'));
            $this->assertSame($before, $sub->fresh()->getAttributes());
            $sub->update(['status' => 'refunded']);
            $this->getJson('/api/v1/owner/statistics?country=UG')->assertForbidden();
        }
        $offers = $this->getJson('/api/v1/marketplace/catalog/UG')->assertOk()->json('data.offers');
        foreach (collect($offers)->where('kind', 'owner_plan')->whereIn('code', ['professional-landlord', 'enterprise']) as $offer) {
            $this->assertContains('advanced_statistics', $offer['available_features']);
            $this->assertNotContains('financial_reports', $offer['available_features']);
        }
    }

    public function test_pending_and_future_subscriptions_do_not_grant_current_access(): void
    {
        $owner = User::factory()->create();
        $this->subscription($owner, ['status' => 'pending']);
        $future = $this->subscription($owner, ['plan_name' => 'Next plan', 'starts_at' => now()->addDays(10), 'ends_at' => now()->addDays(40), 'grace_ends_at' => now()->addDays(40)]);
        $this->actingAs($owner)->getJson(self::PATH)->assertOk()
            ->assertJsonPath('data.current_plan.status', 'free')->assertJsonPath('data.listings.limit', 3)
            ->assertJsonPath('data.available_features', ['basic_statistics'])
            ->assertJsonPath('data.next_plan.name', 'Next plan');
        $future->update(['status' => 'refunded']);
        $this->getJson(self::PATH)->assertJsonPath('data.next_plan', null);
    }

    public function test_cancelled_access_survives_grace_then_reverts_without_unpublishing(): void
    {
        $owner = User::factory()->create();
        $sub = $this->subscription($owner, ['cancelled_at' => now(), 'ends_at' => now()->subHour(), 'grace_ends_at' => now()->addDay()]);
        Property::factory()->count(4)->create(['owner_id' => $owner->id, 'country' => 'UG', 'status' => 'approved', 'is_available' => true]);
        $this->actingAs($owner)->getJson(self::PATH)->assertJsonPath('data.current_plan.status', 'grace')
            ->assertJsonPath('data.listings.limit', 30)->assertJsonPath('data.boosts.remaining', 0);
        $sub->update(['grace_ends_at' => now()]);
        $this->getJson(self::PATH)->assertJsonPath('data.current_plan.status', 'free')
            ->assertJsonPath('data.listings.over_limit', true)->assertJsonPath('data.listings.remaining', 0);
        $this->assertSame(4, Property::where('is_available', true)->count());
    }

    public function test_boost_usage_includes_scheduled_reservations_but_not_other_accounts_or_previous_months(): void
    {
        $owner = User::factory()->create();
        $sub = $this->subscription($owner);
        $property = Property::factory()->create(['owner_id' => $owner->id]);
        $promotion = ['user_id' => $owner->id, 'property_id' => $property->id, 'subscription_id' => $sub->id,
            'country_code' => 'UG', 'package_code' => 'quick-boost', 'placement' => 'search', 'terms' => [],
            'allowance_month' => now()->startOfMonth(), 'starts_at' => now()->addDay(), 'ends_at' => now()->addDays(2)];
        ListingPromotion::create([...$promotion, 'idempotency_key' => (string) Str::uuid()]);
        ListingPromotion::create([...$promotion, 'idempotency_key' => (string) Str::uuid(), 'allowance_month' => now()->subMonth()->startOfMonth()]);
        $other = User::factory()->create();
        $otherSub = $this->subscription($other);
        ListingPromotion::create([...$promotion, 'idempotency_key' => (string) Str::uuid(), 'user_id' => $other->id, 'subscription_id' => $otherSub->id]);
        MarketplaceFeatureFlag::create(['scope' => 'UG', 'feature' => 'paid_property_promotions', 'enabled' => true]);
        $this->actingAs($owner)->getJson(self::PATH)->assertOk()->assertJsonPath('data.boosts.allowance', 5)
            ->assertJsonPath('data.boosts.used', 1)->assertJsonPath('data.boosts.remaining', 4)->assertJsonPath('data.boosts.enabled', true);
    }

    public function test_organization_overview_is_private_and_does_not_leak_into_personal_allowances(): void
    {
        $owner = User::factory()->create();
        $org = PropertyOrganization::create(['legal_name' => 'Test Owners', 'representative_id' => $owner->id]);
        $sub = $this->subscription($owner, ['organization_id' => $org->id]);
        Property::factory()->create(['property_organization_id' => $org->id, 'country' => 'UG', 'status' => 'approved', 'is_available' => true]);
        $path = self::PATH.'&organization='.$org->public_id;
        $this->actingAs($owner)->getJson($path)->assertOk()->assertJsonPath('data.listings.limit', 30)
            ->assertJsonPath('data.listings.used', 1)->assertJsonPath('data.organization.legal_name', 'Test Owners');
        $this->getJson('/api/v1/owner/statistics?country=UG&organization='.$org->public_id)->assertOk()->assertJsonCount(1, 'data');
        $this->getJson('/api/v1/owner/statistics?country=UG')->assertForbidden();
        $this->getJson(self::PATH)->assertJsonPath('data.listings.limit', 3)->assertJsonPath('data.listings.used', 0)
            ->assertJsonPath('data.available_features', ['basic_statistics']);
        $this->getJson('/api/v1/marketplace/subscriptions?country=UG')->assertJsonCount(0, 'data');
        $this->getJson('/api/v1/marketplace/subscriptions?country=UG&organization='.$org->public_id)->assertJsonPath('data.0.public_id', $sub->public_id);
        $this->actingAs(User::factory()->create())->getJson($path)->assertForbidden();
        $this->getJson('/api/v1/marketplace/subscriptions?organization='.$org->public_id)->assertForbidden();
        $this->getJson('/api/v1/owner/statistics?country=UG&organization='.$org->public_id)->assertForbidden();
    }

    public function test_overview_requires_authentication_and_an_active_configured_market(): void
    {
        $this->getJson(self::PATH)->assertUnauthorized();
        $this->actingAs(User::factory()->create())->getJson('/api/v1/marketplace/subscriptions/overview?country=KE')->assertNotFound();
        $this->getJson('/api/v1/marketplace/subscriptions/overview')->assertUnprocessable();
    }
}
