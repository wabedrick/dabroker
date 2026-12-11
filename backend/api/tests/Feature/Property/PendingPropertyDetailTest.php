<?php

namespace Tests\Feature\Property;

use App\Models\Property;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class PendingPropertyDetailTest extends TestCase
{
    use RefreshDatabase;

    public function test_pending_property_details_are_visible_to_owner_admin_and_super_admin_with_decimal_room_prices(): void
    {
        $this->seed(BasePermissionsSeeder::class);
        $property = Property::factory()->create(['status' => 'pending']);
        $property->rooms()->create(['name' => 'Garden room', 'price' => '125000.50', 'currency' => 'UGX']);
        $url = '/api/v1/properties/'.$property->public_id;
        $this->getJson($url)->assertNotFound();
        $this->actingAs(User::factory()->create(), 'sanctum')->getJson($url)->assertNotFound();
        foreach ([$property->owner, User::factory()->create()->assignRole('admin'), User::factory()->create()->assignRole('super_admin')] as $viewer) {
            $this->actingAs($viewer, 'sanctum')->getJson($url)->assertOk()
                ->assertJsonPath('data.status', 'pending')->assertJsonPath('data.rooms.0.price', '125000.50');
        }
    }
}
