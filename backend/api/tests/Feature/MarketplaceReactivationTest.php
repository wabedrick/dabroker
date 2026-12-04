<?php

namespace Tests\Feature;

use App\Models\Lodging;
use App\Models\Property;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class MarketplaceReactivationTest extends TestCase
{
    use RefreshDatabase;

    public function test_existing_owner_can_pause_but_needs_current_evidence_to_republish(): void
    {
        config(['marketplace.enforce_verification' => true]);
        $owner = User::factory()->create();
        $property = Property::factory()->create(['owner_id' => $owner->id, 'status' => 'approved', 'is_available' => true]);
        $lodging = Lodging::factory()->create(['host_id' => $owner->id, 'status' => 'approved', 'is_available' => true]);

        $this->actingAs($owner);
        foreach (["owner/properties/{$property->public_id}", "host/lodgings/{$lodging->public_id}"] as $path) {
            $this->patchJson("/api/v1/$path", ['is_available' => false])->assertOk();
            $this->patchJson("/api/v1/$path", ['is_available' => true])
                ->assertUnprocessable()->assertJsonValidationErrors('verification');
        }
        $this->assertFalse((bool) $property->fresh()->is_available);
        $this->assertFalse((bool) $lodging->fresh()->is_available);
    }

    public function test_another_owner_cannot_change_listing_availability(): void
    {
        $property = Property::factory()->create(['status' => 'approved', 'is_available' => true]);
        $this->actingAs(User::factory()->create())
            ->patchJson("/api/v1/owner/properties/{$property->public_id}", ['is_available' => false])
            ->assertForbidden();
        $this->assertTrue((bool) $property->fresh()->is_available);
    }
}
