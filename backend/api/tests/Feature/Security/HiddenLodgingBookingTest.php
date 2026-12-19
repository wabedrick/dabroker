<?php

namespace Tests\Feature\Security;

use App\Models\Lodging;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Notification;
use Laravel\Sanctum\Sanctum;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

/** A lodging hidden from guests cannot be booked by anyone who kept its ID. */
class HiddenLodgingBookingTest extends TestCase
{
    use RefreshDatabase;

    public static function hiddenLodgings(): array
    {
        return [
            'paused by the host' => [['status' => 'approved', 'is_available' => false]],
            'awaiting approval' => [['status' => 'pending', 'is_available' => true]],
            'rejected' => [['status' => 'rejected', 'is_available' => true]],
        ];
    }

    #[DataProvider('hiddenLodgings')]
    public function test_hidden_lodgings_do_not_accept_booking_requests(array $state): void
    {
        Notification::fake();
        $lodging = Lodging::factory()->create([...$state, 'price_per_night' => 100, 'max_guests' => 4]);
        Sanctum::actingAs(User::factory()->create(), ['*']);

        $this->postJson('/api/v1/bookings', [
            'lodging_id' => $lodging->public_id,
            'check_in' => now()->addDays(10)->format('Y-m-d'),
            'check_out' => now()->addDays(12)->format('Y-m-d'),
            'guests_count' => 2,
            'rooms_count' => 1,
        ])->assertStatus(422)->assertJsonPath('message', 'This accommodation is not accepting bookings.');

        $this->assertDatabaseCount('bookings', 0);
        Notification::assertNothingSent();
    }
}
