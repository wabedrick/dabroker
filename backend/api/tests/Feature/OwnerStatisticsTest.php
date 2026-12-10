<?php

namespace Tests\Feature;

use App\Models\{MarketplaceSubscription, Property, User};
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class OwnerStatisticsTest extends TestCase
{
    use RefreshDatabase;

    public function test_statistics_require_current_country_entitlement_and_never_include_other_owners(): void
    {
        $this->seed(\Database\Seeders\UgandaMarketplaceSeeder::class);
        $owner = User::factory()->create();
        $mine = Property::factory()->create(['owner_id' => $owner->id, 'country' => 'Uganda']);
        Property::factory()->create(['country' => 'Uganda']);
        $path = '/api/v1/owner/statistics?country=UG';
        $this->actingAs($owner)->getJson($path)->assertForbidden();
        $sub = MarketplaceSubscription::create(['user_id' => $owner->id, 'country_code' => 'UG', 'plan_code' => 'owner-plus',
            'plan_name' => 'Owner Plus', 'currency' => 'UGX', 'price_minor' => 10000, 'status' => 'active',
            'terms' => ['features' => ['advanced_statistics']], 'starts_at' => now(), 'ends_at' => now()->addMonth(), 'grace_ends_at' => now()->addMonth()]);
        $this->getJson($path)->assertOk()->assertJsonCount(1, 'data')->assertJsonPath('data.0.id', $mine->public_id)
            ->assertJsonPath('data.0.enquiries', 0)->assertJsonMissingPath('data.0.owner_id');
        $this->getJson($path.'&days=366')->assertUnprocessable();
        $sub->update(['grace_ends_at' => now()]);
        $this->getJson($path)->assertForbidden();
    }
}
