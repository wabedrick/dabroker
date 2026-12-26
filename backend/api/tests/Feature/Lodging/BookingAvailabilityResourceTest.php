<?php

namespace Tests\Feature\Lodging;

use App\Models\Booking;
use App\Models\Lodging;
use App\Models\LodgingRoom;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class BookingAvailabilityResourceTest extends TestCase
{
    use RefreshDatabase;

    private function requestBooking(Lodging $lodging, array $attributes = []): Booking
    {
        return Booking::factory()->create(array_merge([
            'lodging_id' => $lodging->id, 'check_in' => now()->addDays(2)->startOfDay(),
            'check_out' => now()->addDays(4)->startOfDay(), 'status' => 'pending',
            'rooms_count' => 1, 'guests_count' => 1,
        ], $attributes));
    }

    private function assertAvailability(Booking $booking, int $expected): void
    {
        $this->actingAs($booking->user)->getJson('/api/v1/bookings/'.$booking->public_id)
            ->assertOk()->assertJsonPath('data.available_rooms', $expected);
    }

    public function test_booking_reads_and_approval_work_without_the_cancellation_reason_attribute(): void
    {
        $host = User::factory()->create();
        $booking = $this->requestBooking(Lodging::factory()->create([
            'host_id' => $host->id, 'is_available' => true, 'total_rooms' => 2,
        ]));
        // Simulate records fetched before the additive migration, without changing the schema.
        Booking::retrieved(static function (Booking $record): void {
            unset($record->cancellation_reason);
        });

        $this->actingAs($booking->user)->getJson('/api/v1/bookings')
            ->assertOk()->assertJsonStructure(['data' => [['cancellation_reason']]])
            ->assertJsonPath('data.0.cancellation_reason', null);
        $this->getJson('/api/v1/bookings/'.$booking->public_id)
            ->assertOk()->assertJsonPath('data.public_id', $booking->public_id);
        $this->actingAs($host)->getJson('/api/v1/host/bookings')
            ->assertOk()->assertJsonPath('data.0.public_id', $booking->public_id);
        $this->postJson('/api/v1/host/bookings/'.$booking->public_id.'/reject', ['reason' => 'Repairs'])
            ->assertStatus(503);
        $this->assertDatabaseHas('bookings', ['id' => $booking->id, 'status' => 'pending']);
        $this->postJson('/api/v1/host/bookings/'.$booking->public_id.'/approve')
            ->assertOk()->assertJsonPath('data.status', 'confirmed');
    }

    public function test_guest_bookings_and_host_reservations_include_room_galleries_without_lazy_loading(): void
    {
        config(['media-library.force_lazy_loading' => false]);
        $guest = User::factory()->create();
        $host = User::factory()->create();
        $this->actingAs($guest)->getJson('/api/v1/bookings')->assertOk()->assertJsonCount(0, 'data');

        foreach (['Twin', 'Double'] as $name) {
            $lodging = Lodging::factory()->create(['host_id' => $host->id]);
            $room = $lodging->rooms()->create([
                'name' => $name, 'price' => 100, 'currency' => 'UGX',
                'capacity' => 2, 'quantity' => 3, 'is_available' => true,
            ]);
            $this->requestBooking($lodging, ['user_id' => $guest->id, 'lodging_room_id' => $room->id]);
        }

        $this->getJson('/api/v1/bookings')->assertOk()->assertJsonCount(2, 'data')
            ->assertJsonStructure(['data' => [['lodging_room' => ['name', 'media']]]]);

        $this->requestBooking(Lodging::factory()->create());
        $this->actingAs($host)->getJson('/api/v1/host/bookings')->assertOk()->assertJsonCount(2, 'data')
            ->assertJsonPath('data.0.user.id', $guest->id)
            ->assertJsonStructure(['data' => [['lodging_room' => ['name', 'media']]]]);
    }

    public function test_checkout_boundaries_pending_and_cancelled_requests_do_not_consume_rooms(): void
    {
        $lodging = Lodging::factory()->create(['total_rooms' => 3, 'is_available' => true]);
        $booking = $this->requestBooking($lodging);
        $this->requestBooking($lodging, ['status' => 'confirmed', 'rooms_count' => 3,
            'check_in' => now()->addDay()->startOfDay(), 'check_out' => $booking->check_in]);
        $this->requestBooking($lodging, ['status' => 'confirmed', 'rooms_count' => 3,
            'check_in' => $booking->check_out, 'check_out' => now()->addDays(5)->startOfDay()]);
        $this->requestBooking($lodging, ['status' => 'pending', 'rooms_count' => 3]);
        $this->requestBooking($lodging, ['status' => 'cancelled', 'rooms_count' => 3]);
        $this->assertAvailability($booking, 3);
    }

    public function test_response_uses_peak_nightly_occupancy_instead_of_summing_separate_stays(): void
    {
        $lodging = Lodging::factory()->create(['total_rooms' => 3, 'is_available' => true]);
        $booking = $this->requestBooking($lodging);
        $this->requestBooking($lodging, ['status' => 'confirmed', 'check_out' => now()->addDays(3)->startOfDay()]);
        $this->requestBooking($lodging, ['status' => 'completed', 'check_in' => now()->addDays(3)->startOfDay()]);
        $this->assertAvailability($booking, 2);
    }

    public function test_room_type_availability_also_respects_the_shared_lodging_capacity(): void
    {
        $lodging = Lodging::factory()->create(['total_rooms' => 2, 'is_available' => true]);
        $room = LodgingRoom::create(['lodging_id' => $lodging->id, 'name' => 'Double room', 'price' => 100,
            'currency' => 'UGX', 'capacity' => 2, 'quantity' => 3, 'is_available' => true]);
        $other = LodgingRoom::create(['lodging_id' => $lodging->id, 'name' => 'Twin room', 'price' => 100,
            'currency' => 'UGX', 'capacity' => 2, 'quantity' => 3, 'is_available' => true]);
        $booking = $this->requestBooking($lodging, ['lodging_room_id' => $room->id]);
        $this->requestBooking($lodging, ['lodging_room_id' => $other->id, 'status' => 'confirmed']);
        $this->assertAvailability($booking, 1);
    }

    public function test_blocked_nights_are_reflected_in_booking_details(): void
    {
        $lodging = Lodging::factory()->create(['total_rooms' => 3, 'is_available' => true]);
        $booking = $this->requestBooking($lodging);
        $lodging->availability()->create(['date' => $booking->check_in, 'is_available' => false]);
        $this->assertAvailability($booking, 0);
    }
}
