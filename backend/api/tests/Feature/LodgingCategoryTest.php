<?php

namespace Tests\Feature;

use App\Models\Booking;
use App\Models\Lodging;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class LodgingCategoryTest extends TestCase
{
    use RefreshDatabase;

    public static function propertyTypes(): array
    {
        return [['apartment'], ['hostel'], ['furnished_apartment']];
    }

    #[DataProvider('propertyTypes')]
    public function test_property_only_categories_are_hidden_from_browse_but_preserved_for_hosts(string $type): void
    {
        $host = User::factory()->create();
        $legacy = Lodging::factory()->create(['host_id' => $host->id, 'type' => $type, 'status' => 'approved', 'is_available' => true]);
        $hotel = Lodging::factory()->create(['type' => 'hotel', 'status' => 'approved', 'is_available' => true]);
        $this->getJson('/api/v1/lodgings')->assertOk()->assertJsonCount(1, 'data')->assertJsonPath('data.0.id', $hotel->public_id);
        $this->getJson('/api/v1/lodgings?type='.$type)->assertOk()->assertJsonCount(0, 'data');
        $this->getJson('/api/v1/lodgings/'.$legacy->public_id)->assertNotFound();
        $this->assertFalse($legacy->shouldBeSearchable());
        $this->actingAs($host, 'sanctum')->getJson('/api/v1/host/lodgings/'.$legacy->public_id)->assertOk();
        $this->putJson('/api/v1/host/lodgings/'.$legacy->public_id, ['is_available' => false])->assertOk();
        $this->assertDatabaseHas('lodgings', ['id' => $legacy->id, 'type' => $type, 'deleted_at' => null]);
    }

    #[DataProvider('propertyTypes')]
    public function test_property_only_categories_cannot_be_submitted_as_lodgings(string $type): void
    {
        $this->actingAs(User::factory()->create(), 'sanctum');
        $this->postJson('/api/v1/host/lodgings', [
            'title' => 'Example listing', 'type' => $type, 'price_per_night' => 80000,
            'currency' => 'UGX', 'max_guests' => 2, 'total_rooms' => 2,
            'description' => 'Example description', 'city' => 'Kampala', 'country' => 'Uganda',
        ])->assertUnprocessable()->assertJsonValidationErrors('type');
        $hotel = Lodging::factory()->create(['host_id' => auth()->id(), 'type' => 'hotel']);
        $this->putJson('/api/v1/host/lodgings/'.$hotel->public_id, ['type' => $type])
            ->assertUnprocessable()->assertJsonValidationErrors('type');
    }

    public function test_old_bookings_are_retained_but_new_bookings_for_retired_types_are_blocked(): void
    {
        $guest = User::factory()->create();
        $lodging = Lodging::factory()->create(['type' => 'hostel', 'status' => 'approved', 'is_available' => true]);
        $booking = Booking::factory()->create(['user_id' => $guest->id, 'lodging_id' => $lodging->id]);
        $this->actingAs($guest, 'sanctum')->getJson('/api/v1/bookings')->assertOk()->assertJsonCount(1, 'data');
        $this->postJson('/api/v1/bookings', ['lodging_id' => $lodging->public_id,
            'check_in' => now()->addDays(5)->toDateString(), 'check_out' => now()->addDays(7)->toDateString(),
            'guests_count' => 1, 'rooms_count' => 1])->assertUnprocessable();
        $this->assertDatabaseHas('bookings', ['id' => $booking->id, 'lodging_id' => $lodging->id]);
        $this->assertDatabaseCount('bookings', 1);
    }
}
