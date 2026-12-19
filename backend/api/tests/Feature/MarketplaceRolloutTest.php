<?php

namespace Tests\Feature;

use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Models\User;
use App\Services\MarketplaceEntitlements;
use Database\Seeders\BasePermissionsSeeder;
use Database\Seeders\UgandaMarketplaceSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

class MarketplaceRolloutTest extends TestCase
{
    use RefreshDatabase;
    use \Tests\Concerns\VerifiesPropertyOwners;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed([BasePermissionsSeeder::class, UgandaMarketplaceSeeder::class]);
    }

    public function test_country_override_and_inheritance_keep_checkout_disabled(): void
    {
        $this->getJson('/api/v1/marketplace/catalog/UG')->assertOk()
            ->assertJsonPath('data.configured_features.accommodation_payments', false)
            ->assertJsonPath('data.checkout_available', false);
        $this->getJson('/api/v1/admin/marketplace/feature-flags')->assertUnauthorized();
        $operator = User::factory()->create();
        $operator->givePermissionTo('marketplace.manage_rollout');
        $staffRole = \Spatie\Permission\Models\Role::findOrCreate('admin', 'web');
        $staffRole->syncPermissions([]); // Keep this operator's direct permission narrowly scoped.
        $operator->assignRole($staffRole);
        $this->actingAs($operator)->getJson('/api/v1/admin/marketplace/listing-allowances')->assertForbidden();
        $base = '/api/v1/admin/marketplace/feature-flags';

        $this->putJson("$base/global/accommodation_payments", ['enabled' => true])->assertNoContent();
        $this->putJson("$base/UG/accommodation_payments", ['enabled' => false])->assertNoContent();
        $this->getJson('/api/v1/marketplace/catalog/UG')->assertOk()
            ->assertJsonPath('data.configured_features.accommodation_payments', false);
        $this->putJson("$base/UG/accommodation_payments", ['enabled' => null])->assertNoContent();
        $this->getJson('/api/v1/marketplace/catalog/UG')->assertOk()
            ->assertJsonPath('data.configured_features.accommodation_payments', true)
            ->assertJsonPath('data.checkout_available', false);
        $this->getJson('/api/v1/marketplace/catalog/KE')->assertNotFound();
        $this->assertDatabaseCount('moderation_logs', 3);
    }

    public function test_catalog_price_edits_are_authorized_and_audited_without_duplicate_entries(): void
    {
        $user = User::factory()->create();
        $path = '/api/v1/admin/marketplace/countries/UG/offers/test-owner';
        $payload = ['kind' => 'owner_plan', 'name' => 'Test Owner', 'price_minor' => 10000,
            'terms' => ['active_listings' => 10], 'active' => true];
        $this->actingAs($user)->putJson($path, $payload)->assertForbidden();
        $user->assignRole('admin');
        $this->putJson($path, $payload)->assertOk();
        $this->putJson($path, $payload)->assertOk();
        $this->assertSame(1, DB::table('moderation_logs')->where('action', 'marketplace_offer_updated')->count());
        $this->putJson($path, [...$payload, 'price_minor' => 12000])->assertOk();
        $log = \App\Models\ModerationLog::where('action', 'marketplace_offer_updated')->latest('id')->firstOrFail();
        $this->assertEquals(10000, $log->old_values['price_minor']);
        $this->assertEquals(12000, $log->new_values['price_minor']);
        $this->assertSame($user->id, $log->performed_by);
        $this->assertSame('UG', $log->meta['country_code']);
    }

    public function test_markets_can_be_added_and_renamed_but_keep_their_currency(): void
    {
        $admin = User::factory()->create();
        $admin->assignRole('admin');
        $this->actingAs($admin);
        $market = ['name' => 'Kenya', 'currency' => 'KES', 'currency_symbol' => 'KSh', 'currency_decimals' => 2, 'active' => false];
        $this->putJson('/api/v1/admin/marketplace/countries/ke', $market)->assertNoContent();
        $this->assertDatabaseHas('marketplace_countries', ['code' => 'KE', 'name' => 'Kenya', 'active' => false]);
        $this->putJson('/api/v1/admin/marketplace/countries/KE', [...$market, 'name' => 'Republic of Kenya'])->assertNoContent();
        $this->assertDatabaseHas('marketplace_countries', ['code' => 'KE', 'name' => 'Republic of Kenya']);
        $this->putJson('/api/v1/admin/marketplace/countries/KE', [...$market, 'currency' => 'USD'])->assertConflict();
        $this->putJson('/api/v1/admin/marketplace/countries/KE', [...$market, 'currency_decimals' => 0])->assertConflict();
        $this->putJson('/api/v1/admin/marketplace/countries/K1', $market)->assertUnprocessable();
        $this->assertDatabaseHas('marketplace_countries', ['code' => 'KE', 'currency' => 'KES', 'currency_decimals' => 2]);
    }

    public function test_temporary_allowances_only_raise_the_limit_and_expire_without_unpublishing(): void
    {
        $admin = User::factory()->create();
        $admin->assignRole('admin');
        $owner = User::factory()->create();
        $this->verifyPropertyOwner($owner);
        $this->actingAs($admin)->putJson('/api/v1/admin/marketplace/feature-flags/UG/subscription_enforcement',
            ['enabled' => true])->assertNoContent();
        $attrs = ['owner_id' => $owner->id, 'country' => 'Uganda', 'is_available' => true];
        Property::factory()->count(3)->create([...$attrs, 'status' => 'approved']);
        $fourth = Property::factory()->create([...$attrs, 'status' => 'pending']);
        $fifth = Property::factory()->create([...$attrs, 'status' => 'pending']);
        $approval = "/api/v1/admin/properties/{$fourth->public_id}/approve";
        $this->postJson($approval)->assertUnprocessable()->assertJsonValidationErrors('listing_limit');
        $inactive = Property::factory()->create([...$attrs, 'status' => 'approved', 'is_available' => false]);
        $this->putJson("/api/v1/owner/properties/{$inactive->public_id}", ['is_available' => true])
            ->assertUnprocessable()->assertJsonValidationErrors('listing_limit');

        $entitlements = '/api/v1/admin/marketplace/listing-allowances';
        $grant = $this->postJson($entitlements, [
            'country_code' => 'UG', 'user_id' => $owner->id, 'listing_limit' => 4,
            'starts_at' => now()->subMinute()->setTimezone('Africa/Kampala')->toIso8601String(),
            'ends_at' => now()->addHour()->setTimezone('Africa/Kampala')->toIso8601String(),
        ])->assertCreated()->json('data.public_id');
        $this->postJson($approval)->assertOk();
        $this->travel(2)->hours();
        $this->postJson("/api/v1/admin/properties/{$fifth->public_id}/approve")->assertUnprocessable();
        $this->assertSame(4, Property::approved()->where('owner_id', $owner->id)->where('is_available', true)->count());
        $this->deleteJson("$entitlements/$grant")->assertNoContent();
        $this->deleteJson("$entitlements/$grant")->assertNoContent();
        $this->assertSame(1, DB::table('moderation_logs')->where('action', 'marketplace_listing_allowance_revoked')->count());
    }

    public function test_organization_allowance_does_not_apply_to_staff_personal_listings(): void
    {
        $operator = User::factory()->create();
        $operator->givePermissionTo('marketplace.manage_entitlements');
        $staffRole = \Spatie\Permission\Models\Role::findOrCreate('admin', 'web');
        $staffRole->syncPermissions([]); // Keep this operator's direct permission narrowly scoped.
        $operator->assignRole($staffRole);
        $representative = User::factory()->create();
        $organization = PropertyOrganization::create(['representative_id' => $representative->id, 'legal_name' => 'Owner Co']);
        $this->actingAs($operator)->getJson('/api/v1/admin/marketplace/feature-flags')->assertForbidden();
        $base = '/api/v1/admin/marketplace/listing-allowances';
        $values = [
            'country_code' => 'UG', 'organization_id' => $organization->id, 'listing_limit' => 8,
            'starts_at' => now()->subMinute()->toIso8601String(), 'ends_at' => now()->addDay()->toIso8601String(),
        ];
        $this->postJson($base, [...$values, 'user_id' => $representative->id])->assertUnprocessable();
        $id = $this->postJson($base, $values)->assertCreated()->json('data.public_id');
        $service = app(MarketplaceEntitlements::class);
        $this->assertSame(3, $service->listingLimit('UG', null, $representative->id));
        $this->assertSame(8, $service->listingLimit('UG', $organization->id, null));
        $this->deleteJson("$base/$id")->assertNoContent();
        $this->assertSame(3, $service->listingLimit('UG', $organization->id, null));
    }
}
