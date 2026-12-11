<?php

namespace Tests\Feature;

use App\Models\Lodging;
use App\Models\MarketplaceVerification;
use App\Models\Property;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Concerns\VerifiesPropertyOwners;
use Tests\TestCase;

class PremiumBrowseTest extends TestCase
{
    use RefreshDatabase, VerifiesPropertyOwners;

    public function test_header_location_queries_only_return_nearby_listings_nearest_first(): void
    {
        foreach (['properties', 'lodgings'] as $kind) {
            $ids = [];
            // Deliberately create the farther listing first to verify sorting.
            foreach ([0.4, 0.3, 1.0, null] as $latitude) {
                $attributes = ['latitude' => $latitude, 'longitude' => 32.5,
                    'status' => 'approved', 'is_available' => true];
                $listing = $kind === 'properties'
                    ? Property::factory()->create($attributes)
                    : $this->lodging($attributes);
                $ids[] = $listing->public_id;
            }
            $query = $kind === 'properties'
                ? ['lat' => 0.3, 'lng' => 32.5, 'radius_km' => 50, 'sort' => 'nearest']
                : ['latitude' => 0.3, 'longitude' => 32.5, 'radius' => 50, 'sort_by' => 'nearest'];
            $response = $this->getJson('/api/v1/'.$kind.'?'.http_build_query($query))
                ->assertOk()->assertJsonCount(2, 'data');
            $this->assertSame([$ids[1], $ids[0]], array_column($response->json('data'), 'id'));
        }
    }

    private function lodging(array $attributes = []): Lodging
    {
        return Lodging::factory()->create(array_merge([
            'type' => 'hotel', 'status' => 'approved', 'is_available' => true,
            'total_rooms' => 10, 'max_guests' => 4, 'currency' => 'UGX', 'price_per_night' => 50000,
        ], $attributes));
    }

    public function test_lodging_saves_are_authenticated_idempotent_persistent_and_private(): void
    {
        $lodging = $this->lodging();
        $url = '/api/v1/favorites/lodgings/'.$lodging->public_id;
        $this->postJson($url)->assertUnauthorized();
        $first = User::factory()->create();
        $second = User::factory()->create();
        $this->actingAs($first, 'sanctum')->postJson($url)->assertCreated();
        $this->postJson($url)->assertCreated();
        $this->assertDatabaseCount('lodging_favorites', 1);
        $this->getJson('/api/v1/lodgings')->assertOk()->assertHeader('Cache-Control', 'no-store, private')->assertJsonPath('data.0.is_favorited', true);
        $this->getJson('/api/v1/lodgings/'.$lodging->public_id)->assertOk()->assertJsonPath('data.is_favorited', true);
        $this->getJson('/api/v1/favorites/lodgings')->assertOk()->assertJsonCount(1, 'data');
        $this->actingAs($second, 'sanctum')->getJson('/api/v1/favorites/lodgings')->assertOk()->assertJsonCount(0, 'data');
        $this->getJson('/api/v1/lodgings')->assertJsonPath('data.0.is_favorited', false);
        $this->deleteJson($url)->assertOk();
        $this->assertDatabaseCount('lodging_favorites', 1);
        $this->actingAs($first, 'sanctum')->deleteJson($url)->assertOk();
        $this->assertDatabaseCount('lodging_favorites', 0);
    }

    public function test_hidden_lodgings_cannot_be_saved_or_returned_in_saved_results(): void
    {
        $user = User::factory()->create();
        $this->actingAs($user, 'sanctum');
        foreach ([['status' => 'pending'], ['is_available' => false], ['type' => 'apartment']] as $attributes) {
            $lodging = $this->lodging($attributes);
            $this->postJson('/api/v1/favorites/lodgings/'.$lodging->public_id)->assertUnprocessable();
            $lodging->favoritedBy()->attach($user);
        }
        $this->getJson('/api/v1/favorites/lodgings')->assertOk()->assertJsonCount(0, 'data');
    }

    public function test_selected_dates_have_server_calculated_one_room_listed_totals(): void
    {
        $lodging = $this->lodging();
        $start = now()->addDays(2)->toDateString();
        $end = now()->addDays(5)->toDateString();
        $this->getJson('/api/v1/lodgings')->assertOk()
            ->assertJsonPath('data.0.stay_quote', null)->assertJsonPath('data.0.is_favorited', false)
            ->assertJsonPath('data.0.ratings_count', 0);
        $url = '/api/v1/lodgings?check_in='.$start.'&check_out='.$end.'&guests=2';
        $this->getJson($url)->assertOk()->assertJsonPath('data.0.stay_quote', [
            'total' => '150000.00', 'currency' => 'UGX', 'nights' => 3, 'rooms' => 1, 'basis' => 'listing_rate',
        ]);
        $lodging->update(['price_per_night' => 60000]);
        $this->getJson($url)->assertJsonPath('data.0.stay_quote.total', '180000.00');
        $this->assertDatabaseCount('bookings', 0);
        $this->getJson('/api/v1/lodgings?check_in='.$start)->assertUnprocessable();
        $this->getJson('/api/v1/lodgings?check_in='.$start.'&check_out='.$start)->assertUnprocessable();
        $this->getJson('/api/v1/lodgings?check_in=invalid&check_out='.$end)->assertUnprocessable();
    }

    public function test_saved_properties_hide_withdrawn_listings_and_keep_verified_owner_badges(): void
    {
        $this->seed(BasePermissionsSeeder::class);
        $owner = User::factory()->create(['preferred_role' => 'seller']);
        $owner->assignRole('seller');
        $this->verifyPropertyOwner($owner);
        $property = Property::factory()->create(['owner_id' => $owner->id, 'status' => 'approved', 'is_available' => true]);
        $buyer = User::factory()->create();
        $this->actingAs($buyer, 'sanctum')->postJson('/api/v1/favorites/properties/'.$property->public_id)->assertCreated();
        $this->getJson('/api/v1/favorites/properties')->assertOk()->assertHeader('Cache-Control', 'no-store, private')
            ->assertJsonPath('data.0.is_favorited', true)->assertJsonPath('data.0.metadata.owner_identity_verified', true);
        $property->update(['status' => 'pending']);
        $this->getJson('/api/v1/favorites/properties')->assertOk()->assertJsonCount(0, 'data');
    }

    public function test_owner_badge_uses_latest_identity_review_and_does_not_expose_private_fields(): void
    {
        $this->seed(BasePermissionsSeeder::class);
        $owner = User::factory()->create(['preferred_role' => 'seller']);
        $owner->assignRole('seller');
        Property::factory()->create(['owner_id' => $owner->id, 'status' => 'approved',
            'metadata' => ['owner_identity_verified' => true]]);
        $this->getJson('/api/v1/properties')->assertOk()->assertJsonPath('data.0.metadata.owner_identity_verified', false);
        $this->verifyPropertyOwner($owner);
        $response = $this->getJson('/api/v1/properties')->assertOk()
            ->assertJsonPath('data.0.metadata.owner_identity_verified', true);
        $this->assertStringNotContainsString($owner->email, $response->getContent());
        MarketplaceVerification::create(['kind' => 'identity', 'submitted_by' => $owner->id, 'status' => 'pending']);
        $this->getJson('/api/v1/properties')->assertOk()->assertJsonPath('data.0.metadata.owner_identity_verified', false);
    }
}
