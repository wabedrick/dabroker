<?php

namespace Tests\Feature;

use App\Models\MarketplaceFeatureFlag;
use App\Models\MarketplaceOffer;
use App\Models\MarketplaceSubscription;
use App\Models\Property;
use App\Models\User;
use App\Services\MarketplaceEntitlements;
use Database\Seeders\UgandaMarketplaceSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class SubscriptionBillingTest extends TestCase
{
    use RefreshDatabase;
    use \Tests\Concerns\VerifiesPropertyOwners;
    use \Tests\Concerns\VerifiesPropertyOwners;

    private function setupBilling(): User
    {
        config(['marketplace.sandbox_billing' => true, 'marketplace.mock_webhook_secret' => str_repeat('test-only-', 4)]);
        $this->seed(UgandaMarketplaceSeeder::class);
        MarketplaceFeatureFlag::create(['scope' => 'UG', 'feature' => 'subscription_purchases', 'enabled' => true]);
        $offer = MarketplaceOffer::where('code', 'owner-plus')->firstOrFail();
        $offer->update(['terms' => [...$offer->terms, 'grace_days' => 3]]);
        $user = User::factory()->create()->fresh();
        $this->actingAs($user);

        return $user;
    }

    private function checkout(array $extra = [])
    {
        return $this->postJson('/api/v1/marketplace/subscription-checkouts', [
            'country' => 'UG', 'plan' => 'owner-plus', 'interval' => 'monthly',
            'idempotency_key' => (string) Str::uuid(), ...$extra,
        ]);
    }

    private function event(string $payment, array $extra = [], bool $signed = true)
    {
        $body = json_encode(['event_id' => 'event-'.$payment, 'payment' => $payment, 'reference' => 'mock-'.$payment,
            'currency' => 'UGX', 'amount_minor' => 10000, 'status' => 'paid', ...$extra]);
        $time = (string) now()->timestamp;

        return $this->call('POST', '/api/v1/marketplace/webhooks/mock', [], [], [], [
            'CONTENT_TYPE' => 'application/json', 'HTTP_ACCEPT' => 'application/json',
            'HTTP_X_MARKETPLACE_TIMESTAMP' => $time,
            'HTTP_X_MARKETPLACE_SIGNATURE' => $signed ? hash_hmac('sha256', $time.'.'.$body, config('marketplace.mock_webhook_secret')) : 'invalid',
        ], $body);
    }

    public function test_signed_verified_payment_activates_once_using_server_price_and_snapshot(): void
    {
        $user = $this->setupBilling();
        $key = (string) Str::uuid();
        $id = $this->checkout(['idempotency_key' => $key, 'amount_minor' => 1, 'status' => 'paid'])
            ->assertCreated()->assertJsonPath('data.amount_minor', 10000)->assertJsonPath('data.sandbox', true)->json('data.public_id');
        $this->assertSame(3, app(MarketplaceEntitlements::class)->listingLimit('UG', null, $user->id));
        $this->checkout(['idempotency_key' => $key])->assertOk()->assertJsonPath('data.public_id', $id);
        $this->checkout(['idempotency_key' => $key, 'plan' => 'enterprise'])->assertConflict();
        $this->event($id, signed: false)->assertUnauthorized();
        $this->event($id, ['status' => 'not-a-status'], signed: false)->assertUnauthorized();
        $this->event($id, ['amount_minor' => 1])->assertConflict();
        $this->assertDatabaseCount('marketplace_payment_events', 0);
        MarketplaceOffer::where('code', 'owner-plus')->update(['price_minor' => 900000, 'terms' => ['active_listings' => 1]]);
        $this->event($id)->assertNoContent();
        $this->event($id)->assertNoContent();
        $this->assertSame(10, app(MarketplaceEntitlements::class)->listingLimit('UG', null, $user->id));
        $this->assertDatabaseCount('marketplace_payment_events', 1);
        $this->assertDatabaseCount('moderation_logs', 1);
        $this->event($id, ['status' => 'failed'])->assertConflict();
        $this->actingAs(User::factory()->create())->getJson("/api/v1/marketplace/payments/$id")->assertForbidden();
    }

    public function test_manual_renewal_is_scheduled_without_double_charging_current_entitlements(): void
    {
        $user = $this->setupBilling();
        $id = $this->checkout()->assertCreated()->json('data.public_id');
        $this->event($id)->assertNoContent();
        $first = MarketplaceSubscription::firstOrFail();
        $nextId = $this->checkout(['plan' => 'professional-landlord'])->assertCreated()->json('data.public_id');
        $this->event($nextId, ['amount_minor' => 25000])->assertNoContent();
        $next = MarketplaceSubscription::latest('id')->firstOrFail();
        $this->assertTrue($next->starts_at->equalTo($first->ends_at));
        $this->assertTrue($first->fresh()->grace_ends_at->equalTo($next->starts_at));
        $this->assertSame(10, app(MarketplaceEntitlements::class)->listingLimit('UG', null, $user->id));
        $this->checkout()->assertConflict();
        $this->travelTo($next->starts_at);
        $this->assertSame(30, app(MarketplaceEntitlements::class)->listingLimit('UG', null, $user->id));
    }

    public function test_failed_and_cancelled_checkouts_do_not_activate_and_sandbox_is_fail_closed(): void
    {
        $user = $this->setupBilling();
        $id = $this->checkout()->assertCreated()->json('data.public_id');
        $this->event($id, ['status' => 'failed'])->assertNoContent();
        $this->assertSame(3, app(MarketplaceEntitlements::class)->listingLimit('UG', null, $user->id));
        $next = $this->checkout()->assertCreated()->json('data.public_id');
        $subscription = MarketplaceSubscription::latest('id')->firstOrFail();
        $this->postJson("/api/v1/marketplace/subscriptions/{$subscription->public_id}/cancel")->assertOk();
        $this->assertDatabaseHas('marketplace_payment_intents', ['public_id' => $next, 'status' => 'cancelled']);
        $this->event($next)->assertConflict();
        config(['marketplace.sandbox_billing' => false]);
        $this->checkout()->assertConflict();
        config(['marketplace.sandbox_billing' => true]);
        $this->app->detectEnvironment(fn () => 'production');
        $this->checkout()->assertConflict();
        $this->event($id)->assertConflict();
    }

    public function test_refunds_are_authorized_idempotent_bounded_and_preserve_financial_history(): void
    {
        $owner = $this->setupBilling();
        $this->seed(\Database\Seeders\BasePermissionsSeeder::class);
        $id = $this->checkout()->assertCreated()->json('data.public_id');
        $this->event($id)->assertNoContent();
        $path = "/api/v1/admin/marketplace/payments/$id/refunds";
        $payload = ['idempotency_key' => (string) Str::uuid(), 'amount_minor' => 3000, 'reason' => 'Development refund test'];
        $this->postJson($path, $payload)->assertForbidden();
        $this->getJson('/api/v1/admin/marketplace/payments')->assertForbidden();
        $reviewer = User::factory()->create();
        $reviewer->givePermissionTo('marketplace.manage_billing');
        $reviewer->assignRole(\Spatie\Permission\Models\Role::findOrCreate('admin', 'web'));
        $this->actingAs($reviewer)->getJson('/api/v1/admin/marketplace/payments')->assertOk()->assertJsonCount(1, 'data');
        $this->actingAs($reviewer)->postJson($path, $payload)->assertOk()->assertJsonPath('data.sandbox', true);
        $this->postJson($path, $payload)->assertOk();
        $this->postJson($path, [...$payload, 'amount_minor' => 4000])->assertConflict();
        $this->postJson($path, [...$payload, 'idempotency_key' => (string) Str::uuid(), 'amount_minor' => 8000])->assertUnprocessable();
        $this->assertSame(10, app(MarketplaceEntitlements::class)->listingLimit('UG', null, $owner->id));
        $this->postJson($path, [...$payload, 'idempotency_key' => (string) Str::uuid(), 'amount_minor' => 7000])->assertOk();
        $this->assertSame(3, app(MarketplaceEntitlements::class)->listingLimit('UG', null, $owner->id));
        $this->event($id, ['event_id' => 'late-replay'])->assertNoContent();
        $this->assertDatabaseHas('marketplace_payment_intents', ['public_id' => $id, 'status' => 'refunded', 'amount_minor' => 10000, 'refunded_minor' => 10000]);
        $this->assertDatabaseCount('marketplace_refunds', 2);
        $this->actingAs($owner)->getJson("/api/v1/marketplace/payments/$id")->assertOk()
            ->assertJsonPath('data.receipt', $id)->assertJsonCount(2, 'data.refunds')->assertJsonMissingPath('data.refunds.0.performed_by');
    }

    public function test_paid_promotion_activates_only_after_verification_and_full_refund_removes_placement(): void
    {
        $owner = $this->setupBilling();
        $this->verifyPropertyOwner($owner);
        $this->seed(\Database\Seeders\BasePermissionsSeeder::class);
        MarketplaceFeatureFlag::create(['scope' => 'UG', 'feature' => 'paid_property_promotions', 'enabled' => true]);
        $property = \App\Models\Property::factory()->create(['owner_id' => $owner->id, 'country' => 'Uganda', 'city' => 'Kampala', 'status' => 'approved', 'is_available' => true]);
        $path = "/api/v1/marketplace/properties/{$property->public_id}/promotion-checkouts";
        $payload = ['package' => 'featured-property', 'idempotency_key' => (string) Str::uuid(), 'amount_minor' => 1];
        $id = $this->postJson($path, $payload)->assertCreated()->assertJsonPath('data.amount_minor', 5000)->json('data.public_id');
        $this->postJson($path, $payload)->assertOk();
        $this->getJson('/api/v1/properties/promoted?placement=featured&city=Kampala')->assertOk()->assertJsonCount(0, 'data');
        $this->event($id, ['amount_minor' => 5000])->assertNoContent();
        $this->event($id, ['amount_minor' => 5000])->assertNoContent();
        $this->getJson('/api/v1/properties/promoted?placement=featured&city=Kampala')->assertOk()
            ->assertJsonPath('data.0.id', $property->public_id)->assertJsonPath('data.0.metadata.promotion_label', 'Featured');
        $this->getJson('/api/v1/properties/promoted?placement=featured&city=Gulu')->assertJsonCount(0, 'data');
        $this->getJson('/api/v1/properties/promoted?placement=homepage')->assertJsonCount(0, 'data');
        $this->assertDatabaseCount('listing_promotions', 1);
        $this->assertDatabaseCount('marketplace_subscriptions', 0);
        $reviewer = User::factory()->create();
        $reviewer->givePermissionTo('marketplace.manage_billing');
        $reviewer->assignRole(\Spatie\Permission\Models\Role::findOrCreate('admin', 'web'));
        $this->actingAs($reviewer)->postJson("/api/v1/admin/marketplace/payments/$id/refunds", [
            'amount_minor' => 5000, 'reason' => 'Sandbox refund', 'idempotency_key' => (string) Str::uuid(),
        ])->assertOk();
        $this->getJson('/api/v1/properties/promoted?placement=featured')->assertJsonCount(0, 'data');
        $this->assertDatabaseCount('listing_promotions', 1);
        $this->actingAs($owner)->getJson('/api/v1/marketplace/promotions')->assertJsonPath('data.0.state', 'refunded')
            ->assertJsonMissingPath('data.0.payment')->assertJsonMissingPath('data.0.subscription');
        $this->postJson($path, [...$payload, 'idempotency_key' => (string) Str::uuid()])->assertCreated();
    }

    public function test_organization_subscription_does_not_grant_personal_listing_entitlements(): void
    {
        $owner = $this->setupBilling();
        $org = \App\Models\PropertyOrganization::create(['representative_id' => $owner->id, 'legal_name' => 'Example Owners']);
        $this->checkout(['plan' => 'enterprise', 'organization' => $org->public_id])->assertForbidden();
        \App\Models\MarketplaceVerification::create(['kind' => 'organization', 'organization_id' => $org->id, 'submitted_by' => $owner->id,
            'consent_version' => 'v1', 'status' => 'approved', 'reviewed_at' => now()]);
        $id = $this->checkout(['plan' => 'enterprise', 'organization' => $org->public_id])->assertCreated()->json('data.public_id');
        $this->event($id, ['amount_minor' => 75000])->assertNoContent();
        $entitlements = app(MarketplaceEntitlements::class);
        $this->assertSame(150, $entitlements->listingLimit('UG', $org->id, $owner->id));
        $this->assertSame(3, $entitlements->listingLimit('UG', null, $owner->id));
        $this->assertFalse($entitlements->hasFeature('UG', $owner->id, 'portfolio'));
    }

    public function test_organization_listing_selection_covers_only_that_organizations_listings(): void
    {
        $owner = $this->setupBilling();
        $org = \App\Models\PropertyOrganization::create(['representative_id' => $owner->id, 'legal_name' => 'Example Owners']);
        \App\Models\MarketplaceVerification::create(['kind' => 'organization', 'organization_id' => $org->id, 'submitted_by' => $owner->id,
            'consent_version' => 'v1', 'status' => 'approved', 'reviewed_at' => now()]);
        $id = $this->checkout(['plan' => 'enterprise', 'organization' => $org->public_id])->assertCreated()->json('data.public_id');
        $this->event($id, ['amount_minor' => 75000])->assertNoContent();
        $this->verifyPropertyOwner($owner);
        $listing = ['country' => 'Uganda', 'status' => 'approved', 'is_available' => true];
        $orgListings = Property::factory()->count(2)->create([...$listing, 'owner_id' => $owner->id, 'property_organization_id' => $org->id]);
        $personal = Property::factory()->create([...$listing, 'owner_id' => $owner->id]);
        $path = '/api/v1/marketplace/subscriptions/listing-selection';

        $this->putJson($path, ['country' => 'UG', 'organization' => $org->public_id, 'properties' => [$personal->public_id]])->assertForbidden();
        $this->putJson($path, ['country' => 'UG', 'organization' => $org->public_id, 'properties' => [$orgListings[0]->public_id]])->assertNoContent();
        $this->assertTrue($orgListings[0]->fresh()->is_available);
        $this->assertFalse($orgListings[1]->fresh()->is_available);
        $this->assertTrue($personal->fresh()->is_available);
        $this->assertDatabaseHas('moderation_logs', ['action' => 'subscription_listings_selected', 'performed_by' => $owner->id]);

        $this->actingAs(User::factory()->create())
            ->putJson($path, ['country' => 'UG', 'organization' => $org->public_id, 'properties' => []])->assertForbidden();
        $this->assertFalse($orgListings[1]->fresh()->is_available);
    }

    public function test_organization_staff_limit_preserves_existing_members_after_expiry(): void
    {
        $owner = $this->setupBilling();
        MarketplaceFeatureFlag::create(['scope' => 'UG', 'feature' => 'subscription_enforcement', 'enabled' => true]);
        $org = \App\Models\PropertyOrganization::create(['representative_id' => $owner->id, 'legal_name' => 'Staff Test Owners']);
        $subscription = MarketplaceSubscription::create(['user_id' => $owner->id, 'organization_id' => $org->id,
            'country_code' => 'UG', 'plan_code' => 'enterprise', 'plan_name' => 'Enterprise', 'currency' => 'UGX',
            'price_minor' => 75000, 'terms' => ['staff_accounts' => 1], 'status' => 'active',
            'starts_at' => now(), 'ends_at' => now()->addMonth(), 'grace_ends_at' => now()->addMonth()]);
        $first = User::factory()->create();
        $second = User::factory()->create();
        $path = "/api/v1/marketplace/organizations/{$org->public_id}/members";
        $this->postJson($path, ['user_id' => $first->id])->assertNoContent();
        $this->postJson($path, ['user_id' => $first->id])->assertNoContent();
        $this->postJson($path, ['user_id' => $second->id])->assertUnprocessable();
        $subscription->update(['status' => 'expired']);
        $this->getJson($path)->assertJsonCount(1, 'data');
        $this->postJson($path, ['user_id' => $second->id])->assertUnprocessable();
        $this->assertDatabaseCount('property_organization_members', 1);
    }

    public function test_annual_pricing_is_configured_and_pending_checkout_cancellation_is_idempotent(): void
    {
        $this->setupBilling();
        $this->checkout(['interval' => 'annual'])->assertUnprocessable();
        $offer = MarketplaceOffer::where('code', 'owner-plus')->firstOrFail();
        $offer->update(['annual_price_minor' => 95000]);
        $id = $this->checkout(['interval' => 'annual'])->assertCreated()->assertJsonPath('data.amount_minor', 95000)->json('data.public_id');
        $path = "/api/v1/marketplace/payments/$id/cancel";
        $this->postJson($path)->assertNoContent();
        $this->postJson($path)->assertNoContent();
        $this->event($id, ['amount_minor' => 95000])->assertConflict();
        $this->assertDatabaseHas('marketplace_subscriptions', ['status' => 'cancelled', 'billing_interval' => 'annual']);
        $this->assertDatabaseCount('marketplace_payment_events', 0);
    }
}
