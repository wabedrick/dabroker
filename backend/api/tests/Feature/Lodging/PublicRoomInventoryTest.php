<?php

namespace Tests\Feature\Lodging;

use App\Models\Booking;
use App\Models\Lodging;
use App\Models\LodgingRoom;
use App\Services\BookingStatusService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class PublicRoomInventoryTest extends TestCase
{
    use RefreshDatabase;

    private function dates(): array
    {
        return [now()->addDays(2)->toDateString(), now()->addDays(4)->toDateString()];
    }

    private function url(Lodging $lodging): string
    {
        [$start, $end] = $this->dates();

        return '/api/v1/lodgings/'.$lodging->public_id.'/availability?check_in='.$start.'&check_out='.$end;
    }

    private function room(Lodging $lodging, string $name, int $quantity): LodgingRoom
    {
        return $lodging->rooms()->create(['name' => $name, 'room_type' => $name,
            'quantity' => $quantity, 'price' => 100, 'capacity' => 2, 'currency' => 'UGX', 'is_available' => true]);
    }

    private function booking(Lodging $lodging, array $attributes = []): Booking
    {
        [$start, $end] = $this->dates();

        return Booking::factory()->create(array_merge(['lodging_id' => $lodging->id,
            'check_in' => $start, 'check_out' => $end, 'status' => 'pending', 'rooms_count' => 1], $attributes));
    }

    public function test_confirmed_bookings_reduce_public_totals_and_the_selected_room_type_and_cancellation_restores_them(): void
    {
        $lodging = Lodging::factory()->create(['status' => 'approved', 'is_available' => true, 'total_rooms' => 5]);
        $double = $this->room($lodging, 'Double', 3);
        $suite = $this->room($lodging, 'Suite', 2);
        $booking = $this->booking($lodging, ['lodging_room_id' => $double->id, 'rooms_count' => 2]);
        $this->getJson($this->url($lodging))->assertOk()->assertJsonPath('available_rooms', 5)
            ->assertJsonPath('rooms.0.available_rooms', 3)->assertJsonPath('rooms.1.available_rooms', 2);
        $service = app(BookingStatusService::class);
        $service->change($booking, 'confirmed', $lodging->host_id, true);
        $this->getJson($this->url($lodging))->assertOk()->assertHeader('Cache-Control', 'no-store, private')
            ->assertJsonPath('available_rooms', 3)->assertJsonPath('rooms.0.available_rooms', 1)
            ->assertJsonPath('rooms.0.room_type', 'Double')->assertJsonPath('rooms.1.available_rooms', 2);
        $service->change($booking->fresh(), 'confirmed', $lodging->host_id, true);
        $this->assertSame(5, $lodging->fresh()->total_rooms);
        $this->assertSame(3, $double->fresh()->quantity);
        $this->getJson($this->url($lodging).'&lodging_room_id='.$double->public_id)->assertOk()->assertJsonPath('available_rooms', 1);
        $service->change($booking->fresh(), 'cancelled', $booking->user_id, reason: 'Change of plans');
        $this->getJson($this->url($lodging))->assertOk()->assertJsonPath('available_rooms', 5)->assertJsonPath('rooms.0.available_rooms', 3);
    }

    public function test_consecutive_stays_and_checkout_boundaries_match_search_and_public_inventory(): void
    {
        $lodging = Lodging::factory()->create(['status' => 'approved', 'is_available' => true, 'total_rooms' => 2]);
        [$start, $end] = $this->dates();
        $middle = now()->addDays(3)->toDateString();
        $this->booking($lodging, ['status' => 'confirmed', 'check_out' => $middle]);
        $this->booking($lodging, ['status' => 'completed', 'check_in' => $middle]);
        $this->booking($lodging, ['status' => 'confirmed', 'rooms_count' => 2,
            'check_in' => now()->addDay()->toDateString(), 'check_out' => $start]);
        $this->getJson($this->url($lodging))->assertOk()->assertJsonPath('available_rooms', 1);
        $this->getJson('/api/v1/lodgings?check_in='.$start.'&check_out='.$end)->assertOk()->assertJsonCount(1, 'data');
        $this->getJson('/api/v1/lodgings?check_in='.$start.'&check_out='.$end.'&rooms_count=2')->assertOk()->assertJsonCount(0, 'data');
        $lodging->availability()->create(['date' => $start, 'is_available' => false]);
        $this->getJson($this->url($lodging))->assertOk()->assertJsonPath('available_rooms', 0);
        $this->getJson('/api/v1/lodgings?check_in='.$start.'&check_out='.$end)->assertOk()->assertJsonCount(0, 'data');
    }

    public function test_sold_out_room_type_cannot_be_confirmed_when_the_hotel_has_other_rooms(): void
    {
        $lodging = Lodging::factory()->create(['status' => 'approved', 'is_available' => true, 'total_rooms' => 5]);
        $suite = $this->room($lodging, 'Suite', 1);
        $this->booking($lodging, ['lodging_room_id' => $suite->id, 'status' => 'confirmed']);
        $pending = $this->booking($lodging, ['lodging_room_id' => $suite->id]);
        $this->getJson($this->url($lodging))->assertOk()->assertJsonPath('available_rooms', 4)->assertJsonPath('rooms.0.available_rooms', 0);
        try {
            app(BookingStatusService::class)->change($pending, 'confirmed', $lodging->host_id, true);
            $this->fail('A sold-out room type was confirmed.');
        } catch (\Symfony\Component\HttpKernel\Exception\HttpException $error) {
            $this->assertSame(409, $error->getStatusCode());
        }
        $this->assertSame('pending', $pending->fresh()->status);
    }

    public function test_unavailable_types_and_untyped_reservations_respect_shared_capacity(): void
    {
        $lodging = Lodging::factory()->create(['status' => 'approved', 'is_available' => true, 'total_rooms' => 2]);
        $double = $this->room($lodging, 'Double', 3);
        $suite = $this->room($lodging, 'Suite', 1);
        $suite->update(['is_available' => false]);
        $this->booking($lodging, ['status' => 'confirmed']);
        $this->getJson($this->url($lodging))->assertOk()->assertJsonPath('available_rooms', 1)
            ->assertJsonPath('rooms.0.available_rooms', 1)->assertJsonPath('rooms.1.available_rooms', 0);
        $other = Lodging::factory()->create();
        $foreign = $this->room($other, 'Foreign room', 1);
        $this->getJson($this->url($lodging).'&lodging_room_id='.$foreign->public_id)->assertNotFound();
    }

    public function test_non_public_lodging_inventory_is_not_exposed_and_invalid_dates_are_rejected(): void
    {
        $lodging = Lodging::factory()->create(['status' => 'pending']);
        $this->getJson($this->url($lodging))->assertNotFound();
        $lodging->update(['status' => 'approved', 'is_available' => true]);
        $this->getJson('/api/v1/lodgings/'.$lodging->public_id.'/availability?check_in=invalid&check_out=invalid')->assertUnprocessable();
        $this->getJson('/api/v1/lodgings?rooms_count=0')->assertUnprocessable();
    }
}
