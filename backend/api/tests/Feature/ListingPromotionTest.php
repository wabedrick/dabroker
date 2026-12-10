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

class ListingPromotionTest extends TestCase
{
    use RefreshDatabase;
    use \Tests\Concerns\VerifiesPropertyOwners;

    private function owner(): User
    {
        $this->travelTo(\Carbon\Carbon::parse('2026-12-04 10:00:00'));
        $this->seed(UgandaMarketplaceSeeder::class);
        MarketplaceFeatureFlag::create(['scope' => 'UG', 'feature' => 'paid_property_promotions', 'enabled' => true]);
        $owner = User::factory()->create();
        $this->verifyPropertyOwner($owner);
        MarketplaceSubscription::create([
            'user_id' => $owner->id, 'country_code' => 'UG', 'plan_code' => 'owner-plus', 'plan_name' => 'Owner Plus',
            'currency' => 'UGX', 'price_minor' => 0, 'terms' => ['monthly_boosts' => 2], 'status' => 'trialing',
            'starts_at' => now(), 'ends_at' => now()->addDays(14), 'grace_ends_at' => now()->addDays(14), 'trial_started_at' => now(),
        ]);
        $this->actingAs($owner);

        return $owner;
    }

    private function listing(User $owner, array $attributes = []): Property
    {
        return Property::factory()->create([...['owner_id' => $owner->id, 'status' => 'approved', 'is_available' => true,
            'country' => 'Uganda', 'city' => 'Kampala', 'currency' => 'UGX', 'price' => 100000], ...$attributes]);
    }

    private function boost(Property $property, string $key, array $extra = [])
    {
        return $this->postJson("/api/v1/marketplace/properties/{$property->public_id}/included-boost", ['idempotency_key' => $key, ...$extra]);
    }

    public function test_allowance_is_consumed_once_and_cannot_be_overspent_or_used_on_another_account(): void
    {
        $owner = $this->owner();
        $one = $this->listing($owner);
        $two = $this->listing($owner);
        $key = (string) Str::uuid();
        $this->boost($one, $key)->assertCreated();
        $this->boost($one, $key)->assertOk();
        $this->boost($two, $key)->assertConflict();
        $this->boost($one, (string) Str::uuid())->assertConflict();
        $this->boost($two, (string) Str::uuid())->assertCreated();
        $this->boost($this->listing($owner), (string) Str::uuid())->assertConflict();
        $this->boost($this->listing(User::factory()->create()), (string) Str::uuid())->assertForbidden();
        $this->assertDatabaseCount('listing_promotions', 2);
        $this->assertDatabaseCount('moderation_logs', 2);
        $this->actingAs(User::factory()->create())->getJson('/api/v1/marketplace/promotions')->assertOk()->assertJsonCount(0, 'data');
    }

    public function test_only_eligible_properties_can_reserve_scheduled_boosts(): void
    {
        $owner = $this->owner();
        $this->boost($this->listing($owner, ['status' => 'pending']), (string) Str::uuid())->assertConflict();
        $this->boost($this->listing($owner, ['is_available' => false]), (string) Str::uuid())->assertConflict();
        $listing = $this->listing($owner);
        $this->boost($listing, (string) Str::uuid(), ['starts_at' => now()->addMonth()->toIso8601String()])->assertUnprocessable();
        $this->boost($listing, (string) Str::uuid(), ['starts_at' => now()->addDay()->toIso8601String()])->assertCreated();
        $this->getJson('/api/v1/marketplace/promotions')->assertOk()->assertJsonPath('data.0.state', 'scheduled');
        $this->travel(1)->days();
        $this->getJson('/api/v1/marketplace/promotions')->assertJsonPath('data.0.state', 'active');
        $this->travel(1)->days();
        $this->getJson('/api/v1/marketplace/promotions')->assertJsonPath('data.0.state', 'expired');
    }

    public function test_sponsored_positions_preserve_filters_and_expire_without_scheduler(): void
    {
        $owner = $this->owner();
        $boosted = $this->listing($owner);
        $this->boost($boosted, (string) Str::uuid())->assertCreated();
        for ($i = 0; $i < 7; $i++) {
            $this->listing($owner);
        }
        $this->listing($owner, ['city' => 'Gulu']);
        // A listing cannot grant itself a sponsored label through editable metadata.
        $this->listing($owner, ['metadata' => ['promotion_label' => 'Sponsored']]);
        $response = $this->getJson('/api/v1/properties?city=Kampala&per_page=12')->assertOk();
        $this->assertCount(1, array_filter($response->json('data'), fn ($item) => $item['metadata']['promotion_label'] === 'Sponsored'));
        $this->assertSame($boosted->public_id, $response->json('data.0.id'));
        $this->assertNotContains('Gulu', array_column($response->json('data'), 'city'));
        MarketplaceFeatureFlag::query()->update(['enabled' => false]);
        $this->getJson('/api/v1/properties?city=Kampala&per_page=12')->assertJsonPath('data.0.metadata.promotion_label', 'Sponsored');
        $boosted->update(['is_available' => false]);
        $hidden = $this->getJson('/api/v1/properties?city=Kampala&per_page=12')->assertOk();
        $this->assertCount(0, array_filter($hidden->json('data'), fn ($item) => $item['metadata']['promotion_label'] === 'Sponsored'));
        $boosted->update(['is_available' => true]);
        $this->getJson('/api/v1/properties?city=Gulu')->assertJsonCount(1, 'data')->assertJsonPath('data.0.metadata.promotion_label', null);
        $this->travel(2)->days();
        $response = $this->getJson('/api/v1/properties?city=Kampala&per_page=12')->assertOk();
        $this->assertCount(0, array_filter($response->json('data'), fn ($item) => $item['metadata']['promotion_label'] === 'Sponsored'));
    }

    public function test_statistics_exclude_owner_activity_and_stop_after_expiration(): void
    {
        $owner = $this->owner();
        $property = $this->listing($owner);
        for ($i = 0; $i < 3; $i++) {
            $this->listing($owner);
        }
        $this->boost($property, (string) Str::uuid())->assertCreated();
        $promotion = ListingPromotion::firstOrFail();
        $this->getJson('/api/v1/properties')->assertOk();
        $this->getJson("/api/v1/properties/{$property->public_id}")->assertOk();
        $this->assertSame(0, $promotion->fresh()->impressions);
        $this->assertSame(0, $promotion->fresh()->views);
        $this->actingAs(User::factory()->create()->fresh());
        $this->getJson('/api/v1/properties')->assertOk();
        $this->getJson("/api/v1/properties/{$property->public_id}")->assertOk();
        $this->postJson("/api/v1/properties/{$property->public_id}/contact", ['message' => 'Is this property available?'])->assertCreated();
        $this->assertSame(1, $promotion->fresh()->impressions);
        $this->assertSame(1, $promotion->fresh()->views);
        $this->assertSame(1, $promotion->fresh()->enquiries);
        $this->travel(2)->days();
        $this->getJson('/api/v1/properties')->assertOk();
        $this->getJson("/api/v1/properties/{$property->public_id}")->assertOk();
        $this->assertSame(1, $promotion->fresh()->impressions);
        $this->assertSame(1, $promotion->fresh()->views);
    }
}
