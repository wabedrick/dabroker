<?php

namespace Tests\Feature\Lodging;

use App\Models\Auction;
use App\Models\Booking;
use App\Models\Lodging;
use App\Models\Property;
use App\Models\User;
use App\Services\BookingQuoteService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Concerns\VerifiesPropertyOwners;
use Tests\TestCase;

class RoomQuoteAndAuctionTimeTest extends TestCase
{
    use RefreshDatabase, VerifiesPropertyOwners;

    public function test_room_rate_currency_nights_and_room_count_are_used_without_tax_or_a_guest_commission_surcharge(): void
    {
        $lodging = Lodging::factory()->create(['total_rooms' => 10, 'status' => 'approved', 'is_available' => true,
            'currency' => 'UGX', 'price_per_night' => '900000.00']);
        $room = $lodging->rooms()->create(['name' => 'Double', 'quantity' => 5, 'capacity' => 2,
            'price' => '1234.55', 'currency' => 'USD', 'is_available' => true]);
        $quote = app(BookingQuoteService::class)->quote($lodging, $room, 3, 2);
        $this->assertSame('7407.30', $quote['total_price']);
        $this->assertSame('USD', $quote['price_currency']);
        $room->update(['price' => '0.29']);
        $this->assertSame('1.74', app(BookingQuoteService::class)->quote($lodging, $room->fresh(), 3, 2)['total_price']);
        $this->actingAs(User::factory()->create())->postJson('/api/v1/bookings', [
            'lodging_id' => $lodging->public_id, 'lodging_room_id' => $room->public_id,
            'check_in' => now()->addDays(2)->toDateString(), 'check_out' => now()->addDays(5)->toDateString(),
            'rooms_count' => 2, 'guests_count' => 4,
        ])->assertCreated()->assertJsonPath('data.total_price', 1.74)->assertJsonPath('data.price_currency', 'USD')
            ->assertJsonPath('data.taxes_included', false);
    }

    public function test_large_ugx_stays_are_preserved_and_excessive_amounts_are_rejected_before_writing(): void
    {
        $lodging = Lodging::factory()->create(['total_rooms' => 10, 'status' => 'approved', 'is_available' => true,
            'currency' => 'UGX', 'price_per_night' => '900000.00']);
        $this->actingAs(User::factory()->create())->postJson('/api/v1/bookings', [
            'lodging_id' => $lodging->public_id, 'check_in' => now()->addDays(2)->toDateString(),
            'check_out' => now()->addDays(202)->toDateString(), 'rooms_count' => 2, 'guests_count' => 2,
        ])->assertCreated()->assertJsonPath('data.total_price', 360000000);
        $booking = Booking::sole();
        $this->assertEquals('360000000.00', $booking->total_price);
        try {
            (require database_path('migrations/2026_12_14_000001_widen_booking_amount_precision.php'))->down();
            $this->fail('A precision rollback must not truncate an existing booking.');
        } catch (\RuntimeException $error) {
            $this->assertStringContainsString('Cannot shrink', $error->getMessage());
        }
        $this->assertEquals('360000000.00', $booking->fresh()->total_price);
        $room = $lodging->rooms()->create(['name' => 'Suite', 'quantity' => 10, 'capacity' => 2,
            'price' => '9999999999.99', 'currency' => 'UGX', 'is_available' => true]);
        $this->postJson('/api/v1/bookings', [
            'lodging_id' => $lodging->public_id, 'lodging_room_id' => $room->public_id,
            'check_in' => now()->addDays(2)->toDateString(), 'check_out' => now()->addDays(367)->toDateString(),
            'rooms_count' => 5, 'guests_count' => 2,
        ])->assertUnprocessable()->assertJsonValidationErrors('rooms_count');
        $this->assertDatabaseCount('bookings', 1);
    }

    public function test_auction_offset_inputs_round_trip_as_the_same_utc_instants(): void
    {
        $this->travelTo(\Carbon\Carbon::parse('2026-12-20T08:00:00Z'));
        $seller = User::factory()->create();
        $this->verifyPropertyOwner($seller);
        $property = Property::factory()->create(['owner_id' => $seller->id, 'status' => 'approved', 'is_available' => true]);
        $response = $this->actingAs($seller)->postJson('/api/v1/auctions', [
            'property_id' => $property->public_id, 'start_time' => '2026-12-20T12:30:00+03:00',
            'end_time' => '2026-12-20T15:45:00+05:45', 'starting_price' => 100000,
        ])->assertCreated();
        $this->assertSame('2026-12-20T09:30:00+00:00', \Carbon\Carbon::parse($response->json('start_time'))->toIso8601String());
        $this->assertSame('2026-12-20T10:00:00+00:00', \Carbon\Carbon::parse($response->json('end_time'))->toIso8601String());
        $this->assertSame('09:30', Auction::sole()->start_time->format('H:i'));
    }
}
