<?php

namespace Tests\Feature;

use App\Models\Lodging;
use App\Models\PropertyOrganization;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class HostLodgingEditTest extends TestCase
{
    use RefreshDatabase;

    public function test_host_form_contract_saves_listing_rooms_and_photos_separately(): void
    {
        \Illuminate\Support\Facades\Storage::fake('public');
        $this->actingAs(User::factory()->create()->fresh());
        $id = $this->postJson('/api/v1/host/lodgings', [
            'title' => 'Owner apartment', 'type' => 'apartment', 'price_per_night' => '75000',
            'currency' => 'UGX', 'max_guests' => 4, 'total_rooms' => 2,
            'description' => 'A furnished apartment', 'city' => 'Kampala', 'country' => 'Uganda',
            'amenities' => ['WiFi'],
        ])->assertCreated()->assertJsonPath('data.status', 'pending')->json('data.id');
        $path = "/api/v1/host/lodgings/$id";
        $room = $this->postJson("$path/rooms", ['name' => 'Double', 'price' => '75000', 'currency' => 'UGX', 'capacity' => 2])
            ->assertOk()->json('data.id');
        $image = base64_decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aZfkAAAAASUVORK5CYII=');
        $this->post("$path/media", ['file' => \Illuminate\Http\UploadedFile::fake()->createWithContent('room.png', $image)], ['Accept' => 'application/json'])
            ->assertCreated();
        $this->putJson($path, ['title' => 'Updated apartment', 'amenities' => []])->assertOk();
        $this->putJson("$path/rooms/$room", ['price' => '80000'])->assertOk();
        $this->getJson($path)->assertOk()->assertJsonPath('data.title', 'Updated apartment')
            ->assertJsonPath('data.currency', 'UGX')->assertJsonCount(0, 'data.amenities')
            ->assertJsonCount(1, 'data.rooms')->assertJsonCount(1, 'data.media');
    }

    public function test_host_can_load_pending_listing_for_editing_but_other_accounts_cannot(): void
    {
        $host = User::factory()->create();
        $lodging = Lodging::factory()->create(['host_id' => $host->id, 'status' => 'pending']);
        $path = "/api/v1/host/lodgings/{$lodging->public_id}";
        $this->getJson($path)->assertUnauthorized();
        $this->actingAs($host)->getJson($path)->assertOk()
            ->assertJsonPath('data.id', $lodging->public_id)
            ->assertJsonPath('data.status', 'pending')
            ->assertJsonStructure(['data' => ['max_guests', 'total_rooms', 'currency', 'media', 'rooms']]);
        $this->actingAs(User::factory()->create())->getJson($path)->assertForbidden();
        $organization = PropertyOrganization::create(['legal_name' => 'Test Owners', 'representative_id' => User::factory()->create()->id]);
        $lodging->update(['property_organization_id' => $organization->id]);
        $this->actingAs($host)->getJson($path)->assertForbidden();
        $this->getJson('/api/v1/host/lodgings')->assertOk()->assertJsonCount(0, 'data');
    }
}
