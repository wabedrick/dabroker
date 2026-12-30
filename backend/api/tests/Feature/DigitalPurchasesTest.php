<?php

namespace Tests\Feature;

use App\Models\MarketplaceFeatureFlag;
use App\Models\MarketplacePaymentIntent;
use App\Models\MarketplaceSubscription;
use App\Models\Property;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Database\Seeders\UgandaMarketplaceSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\Concerns\VerifiesPropertyOwners;
use Tests\TestCase;

/** Plans and promotions stay off, even when every other switch is on. */
class DigitalPurchasesTest extends TestCase
{
    use RefreshDatabase;
    use VerifiesPropertyOwners;

    private User $owner;

    private Property $property;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed([BasePermissionsSeeder::class, UgandaMarketplaceSeeder::class]);
        config(['marketplace.digital_purchases_enabled' => false, 'marketplace.sandbox_billing' => true]);
        foreach (['subscription_purchases', 'paid_property_promotions', 'included_property_boosts'] as $feature) {
            MarketplaceFeatureFlag::create(['scope' => 'UG', 'feature' => $feature, 'enabled' => true]);
        }
        $this->owner = User::factory()->create();
        $this->verifyPropertyOwner($this->owner);
        $this->property = Property::factory()->create(['owner_id' => $this->owner->id, 'status' => 'approved', 'is_available' => true, 'country' => 'Uganda']);
        $this->actingAs($this->owner, 'sanctum');
    }

    public function test_they_are_off_and_payments_are_not_live_unless_the_server_says_otherwise(): void
    {
        foreach (['MARKETPLACE_DIGITAL_PURCHASES_ENABLED', 'FLUTTERWAVE_LIVE_ENABLED'] as $name) {
            $before = getenv($name);
            putenv($name);
            unset($_ENV[$name], $_SERVER[$name]);
            $file = str_starts_with($name, 'FLUTTER') ? 'flutterwave' : 'marketplace';
            $config = require config_path("{$file}.php");
            if ($before !== false) {
                putenv("{$name}={$before}");
                $_ENV[$name] = $_SERVER[$name] = $before;
            }
            $this->assertFalse($config[$file === 'flutterwave' ? 'live_enabled' : 'digital_purchases_enabled'], $name);
        }
    }

    #[DataProvider('purchases')]
    public function test_a_direct_request_cannot_buy_or_start_one(string $path, array $body, string $environment): void
    {
        $this->app->detectEnvironment(fn (): string => $environment);
        $path = str_replace('PROPERTY', $this->property->public_id, $path);
        $this->postJson("/api/v1/marketplace/{$path}", [...$body, 'idempotency_key' => (string) Str::uuid()])->assertConflict();
        $this->assertSame(0, MarketplacePaymentIntent::count());
        $this->assertSame(0, MarketplaceSubscription::count());
        $this->assertDatabaseCount('listing_promotions', 0);
    }

    public static function purchases(): array
    {
        $cases = [];
        foreach (['testing', 'production'] as $environment) {
            $cases["plan, {$environment}"] = ['subscription-checkouts', ['country' => 'UG', 'plan' => 'owner-plus', 'interval' => 'monthly'], $environment];
            $cases["trial, {$environment}"] = ['subscriptions/trial', ['country' => 'UG', 'plan' => 'owner-plus'], $environment];
            $cases["promotion, {$environment}"] = ['properties/PROPERTY/promotion-checkouts', ['package' => 'featured-property'], $environment];
            $cases["included boost, {$environment}"] = ['properties/PROPERTY/included-boost', [], $environment];
        }

        return $cases;
    }

    public function test_nothing_is_advertised(): void
    {
        $this->getJson('/api/v1/features')->assertOk()->assertExactJson(['data' => ['online_payments' => false, 'digital_purchases' => false]]);
        $this->getJson('/api/v1/marketplace/catalog/UG')->assertOk()->assertJsonPath('data.offers', [])
            ->assertJsonPath('data.country.currency', 'UGX')->assertJsonPath('data.configured_features.subscription_purchases', false);
        $this->getJson("/api/v1/marketplace/properties/{$this->property->public_id}/promotion-catalog")->assertOk()
            ->assertJsonPath('data.offers', [])->assertJsonPath('data.included_boost.can_reserve', false);
    }

    public function test_an_administrator_cannot_switch_one_on_from_the_app(): void
    {
        $admin = User::factory()->create()->assignRole('admin');
        $admin->givePermissionTo('marketplace.manage_rollout');
        $path = '/api/v1/admin/marketplace/feature-flags/global/';
        $this->actingAs($admin, 'sanctum')->putJson($path.'subscription_purchases', ['enabled' => true])->assertConflict();
        $this->putJson($path.'subscription_purchases', ['enabled' => false])->assertNoContent();
        $this->putJson($path.'accommodation_commissions', ['enabled' => true])->assertNoContent();
    }

    public function test_earlier_plans_and_payments_can_still_be_seen(): void
    {
        $plan = MarketplaceSubscription::create(['user_id' => $this->owner->id, 'country_code' => 'UG', 'plan_code' => 'owner-plus', 'plan_name' => 'Owner Plus',
            'currency' => 'UGX', 'price_minor' => 10000, 'terms' => ['monthly_boosts' => 2], 'status' => 'active',
            'starts_at' => now()->subDay(), 'ends_at' => now()->addDays(20), 'grace_ends_at' => now()->addDays(20)]);
        MarketplacePaymentIntent::create(['user_id' => $this->owner->id, 'subscription_id' => $plan->id, 'purpose' => 'subscription', 'provider' => 'mock',
            'idempotency_key' => (string) Str::uuid(), 'amount_minor' => 10000, 'currency' => 'UGX', 'status' => 'paid']);
        $this->getJson('/api/v1/marketplace/subscriptions')->assertOk()->assertJsonPath('data.0.plan_name', 'Owner Plus');
        $this->getJson('/api/v1/marketplace/payments')->assertOk()->assertJsonPath('data.0.status', 'paid');
        $this->assertSame('active', $plan->fresh()->status);
    }
}
