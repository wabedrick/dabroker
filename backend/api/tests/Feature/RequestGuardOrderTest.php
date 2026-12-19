<?php

namespace Tests\Feature;

use App\Enums\PropertyStatus;
use App\Models\Lodging;
use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/**
 * Someone who may not act is refused before their input is checked, so a
 * refused request never learns the validation rules.
 */
class RequestGuardOrderTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(BasePermissionsSeeder::class);
    }

    public function test_only_the_host_may_change_a_lodging_even_with_invalid_input(): void
    {
        $lodging = Lodging::factory()->create();
        $this->actingAs(User::factory()->create())
            ->putJson("/api/v1/host/lodgings/{$lodging->public_id}", ['max_guests' => 'many'])
            ->assertForbidden()->assertJsonPath('message', 'Unauthorized');
        $this->putJson("/api/v1/host/lodgings/{$lodging->public_id}/availability", [])
            ->assertForbidden()->assertJsonPath('message', 'Unauthorized');
    }

    public function test_a_legacy_account_gets_the_review_message_before_its_lodging_is_checked(): void
    {
        $this->actingAs(User::factory()->create(['preferred_role' => 'broker']))
            ->postJson('/api/v1/host/lodgings', [])
            ->assertForbidden()->assertJsonPath('message', 'Complete the legacy account review before adding a lodging.');
    }

    public function test_in_person_verification_is_refused_to_admins_who_are_not_super_admins(): void
    {
        $admin = User::factory()->create();
        $admin->assignRole('admin');
        $property = Property::factory()->create(['status' => PropertyStatus::Approved]);
        $this->actingAs($admin)
            ->postJson("/api/v1/admin/marketplace/properties/{$property->public_id}/verify-owner-in-person", [])
            ->assertForbidden()->assertJsonPath('message', 'Only a super admin can verify an owner in person.');
    }

    public function test_hidden_listings_cannot_be_reported_even_with_invalid_input(): void
    {
        $property = Property::factory()->create(['status' => PropertyStatus::Pending]);
        $this->actingAs(User::factory()->create())
            ->postJson("/api/v1/properties/{$property->public_id}/reports", ['reason' => 'nonsense'])
            ->assertNotFound();
    }

    public function test_only_the_representative_may_invite_members_even_with_invalid_input(): void
    {
        $organization = PropertyOrganization::create(['representative_id' => User::factory()->create()->id, 'legal_name' => 'Example Owners']);
        $this->actingAs(User::factory()->create())
            ->postJson("/api/v1/marketplace/organizations/{$organization->public_id}/members", ['user_id' => 'someone'])
            ->assertNotFound();
    }
}
