<?php

namespace Tests\Feature;

use App\Models\MarketplaceFeatureFlag;
use App\Models\MarketplaceOffer;
use App\Models\Property;
use App\Models\User;
use App\Services\MarketplaceEntitlements;
use Database\Seeders\UgandaMarketplaceSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class MarketplaceSubscriptionTest extends TestCase
{
    use RefreshDatabase;
    use \Tests\Concerns\VerifiesPropertyOwners;

    private function enableTrial(): User
    {
        $this->seed(UgandaMarketplaceSeeder::class);
        MarketplaceFeatureFlag::create(['scope' => 'UG', 'feature' => 'subscription_purchases', 'enabled' => true]);
        $offer = MarketplaceOffer::where('code', 'owner-plus')->firstOrFail();
        $offer->update(['terms' => [...$offer->terms, 'trial_days' => 7]]);
        $user = User::factory()->create()->fresh();
        $this->actingAs($user);

        return $user;
    }

    public function test_trial_snapshots_terms_cannot_be_paid_by_client_and_preserves_access_after_cancellation(): void
    {
        $user = $this->enableTrial();
        $id = $this->postJson('/api/v1/marketplace/subscriptions/trial', [
            'country' => 'UG', 'plan' => 'owner-plus', 'status' => 'active', 'price_minor' => 1,
        ])->assertCreated()->assertJsonPath('data.price_minor', 0)->assertJsonPath('data.status', 'trialing')->json('data.public_id');
        $service = app(MarketplaceEntitlements::class);
        $this->assertSame(10, $service->listingLimit('UG', null, $user->id));
        $this->assertTrue($service->hasFeature('UG', $user->id, 'advanced_statistics'));
        $this->assertSame(3, $service->listingLimit('UG', 999, $user->id));
        MarketplaceOffer::where('code', 'owner-plus')->update(['active' => false, 'terms' => ['active_listings' => 1]]);
        MarketplaceFeatureFlag::query()->update(['enabled' => false]);
        $this->postJson("/api/v1/marketplace/subscriptions/$id/cancel")->assertOk();
        $this->postJson("/api/v1/marketplace/subscriptions/$id/cancel")->assertOk();
        $this->assertDatabaseCount('moderation_logs', 2);
        $this->assertSame(10, $service->listingLimit('UG', null, $user->id));
        $property = Property::factory()->create(['owner_id' => $user->id]);
        $this->travel(8)->days();
        $this->assertSame(3, $service->listingLimit('UG', null, $user->id));
        $this->assertFalse($service->hasFeature('UG', $user->id, 'advanced_statistics'));
        $this->artisan('marketplace:expire-subscriptions')->assertSuccessful();
        $this->assertDatabaseHas('marketplace_subscriptions', ['public_id' => $id, 'status' => 'expired']);
        $this->assertDatabaseHas('properties', ['id' => $property->id]);
    }

    public function test_trial_cannot_be_repeated_or_managed_by_another_account(): void
    {
        $user = $this->enableTrial();
        $payload = ['country' => 'UG', 'plan' => 'owner-plus'];
        $id = $this->postJson('/api/v1/marketplace/subscriptions/trial', $payload)->assertCreated()->json('data.public_id');
        $this->postJson('/api/v1/marketplace/subscriptions/trial', $payload)->assertConflict();
        $this->travel(8)->days();
        $this->postJson('/api/v1/marketplace/subscriptions/trial', $payload)->assertConflict();
        $this->actingAs(User::factory()->create());
        $this->getJson('/api/v1/marketplace/subscriptions')->assertOk()->assertJsonCount(0, 'data');
        $this->postJson("/api/v1/marketplace/subscriptions/$id/cancel")->assertForbidden();
        $this->assertDatabaseCount('marketplace_subscriptions', 1);
    }

    public function test_trials_require_an_enabled_market_flag_and_configured_trial(): void
    {
        $this->enableTrial();
        MarketplaceFeatureFlag::query()->update(['enabled' => false]);
        $path = '/api/v1/marketplace/subscriptions/trial';
        $this->postJson($path, ['country' => 'UG', 'plan' => 'owner-plus'])->assertConflict();
        MarketplaceFeatureFlag::query()->update(['enabled' => true]);
        $this->postJson($path, ['country' => 'UG', 'plan' => 'enterprise'])->assertConflict();
        $this->postJson($path, ['country' => 'KE', 'plan' => 'owner-plus'])->assertNotFound();
        $this->assertDatabaseCount('marketplace_subscriptions', 0);
    }

    public function test_listing_selection_cannot_hide_a_property_during_its_auction(): void
    {
        $user = $this->enableTrial();
        $this->verifyPropertyOwner($user);
        $this->postJson('/api/v1/marketplace/subscriptions/trial', ['country' => 'UG', 'plan' => 'owner-plus'])->assertCreated();
        [$auctioned, $other] = Property::factory()->count(2)->create(['owner_id' => $user->id, 'country' => 'Uganda', 'status' => 'approved', 'is_available' => true]);
        \App\Models\Auction::create(['property_id' => $auctioned->id, 'seller_id' => $user->id, 'starting_price' => 1000,
            'start_time' => now()->subHour(), 'end_time' => now()->addHour(), 'status' => 'active']);
        $path = '/api/v1/marketplace/subscriptions/listing-selection';
        $this->putJson($path, ['country' => 'UG', 'properties' => [$other->public_id]])->assertConflict();
        $this->assertTrue($auctioned->fresh()->is_available);
        $this->putJson($path, ['country' => 'UG', 'properties' => [$auctioned->public_id]])->assertNoContent();
        $this->assertFalse($other->fresh()->is_available);
    }

    public function test_expiry_reminders_are_once_only_and_owner_selects_retained_listings_without_deletion(): void
    {
        $user = $this->enableTrial();
        $this->verifyPropertyOwner($user);
        $this->postJson('/api/v1/marketplace/subscriptions/trial', ['country' => 'UG', 'plan' => 'owner-plus'])->assertCreated();
        $listings = Property::factory()->count(4)->create(['owner_id' => $user->id, 'country' => 'Uganda', 'status' => 'approved', 'is_available' => true]);
        $this->travel(4)->days();
        $this->artisan('marketplace:subscription-reminders')->assertSuccessful();
        $this->artisan('marketplace:subscription-reminders')->assertSuccessful();
        $this->assertDatabaseCount('notifications', 1);
        $this->travel(4)->days();
        $path = '/api/v1/marketplace/subscriptions/listing-selection';
        $this->putJson($path, ['country' => 'UG', 'properties' => $listings->pluck('public_id')->all()])->assertUnprocessable();
        $this->putJson($path, ['country' => 'UG', 'properties' => $listings->take(2)->pluck('public_id')->all()])->assertNoContent();
        $this->assertDatabaseCount('properties', 4);
        $this->assertSame(2, Property::where('is_available', true)->count());
        $other = Property::factory()->create(['status' => 'approved', 'country' => 'Uganda']);
        $this->putJson($path, ['country' => 'UG', 'properties' => [$other->public_id]])->assertForbidden();
        $this->assertSame(2, Property::where('owner_id', $user->id)->where('is_available', true)->count());
    }
}
