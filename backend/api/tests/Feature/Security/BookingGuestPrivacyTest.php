<?php

namespace Tests\Feature\Security;

use App\Models\Booking;
use App\Models\Lodging;
use App\Models\User;
use App\Services\BookingInventory;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/** A host sees who booked and how to email them, not the rest of the guest's account. */
class BookingGuestPrivacyTest extends TestCase
{
    use RefreshDatabase;

    public function test_booking_details_work_for_a_guest_with_no_preferred_role(): void
    {
        $guest = User::factory()->create(['preferred_role' => null]);
        $booking = Booking::factory()->create(['user_id' => $guest->id]);
        $url = '/api/v1/bookings/'.$booking->public_id;
        foreach ([$booking->lodging->host, $guest] as $viewer) {
            $this->actingAs($viewer)->getJson($url)->assertOk()
                ->assertHeader('Cache-Control', 'no-store, private')
                ->assertJsonPath('data.public_id', $booking->public_id)
                ->assertJsonPath('data.user.name', $guest->name)
                ->assertJsonPath('data.user.preferred_role', 'user');
        }
        $this->actingAs(User::factory()->create())->getJson($url)->assertForbidden()
            ->assertHeader('Cache-Control', 'no-store, private');
    }

    public function test_reservation_notifications_only_load_the_hosts_summary_without_inventory(): void
    {
        $host = User::factory()->create();
        $lodging = Lodging::factory()->create(['host_id' => $host->id]);
        $booking = Booking::factory()->create(['lodging_id' => $lodging->id]);
        Booking::factory()->create();
        $this->mock(BookingInventory::class)->shouldNotReceive('availableRooms');

        $this->actingAs($host)->getJson('/api/v1/host/bookings?view=notifications')
            ->assertOk()->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.public_id', $booking->public_id)
            ->assertJsonPath('data.0.lodging.title', $lodging->title)
            ->assertJsonPath('data.0.user.name', $booking->user->name)
            ->assertJsonPath('data.0.status', 'pending')
            ->assertJsonPath('data.0.check_in', $booking->check_in->toDateString())
            ->assertJsonPath('data.0.check_out', $booking->check_out->toDateString())
            ->assertJsonMissingPath('data.0.user.email')
            ->assertJsonMissingPath('data.0.lodging_room')
            ->assertJsonMissingPath('data.0.notes');
    }

    public function test_hosts_see_the_guests_name_and_email_but_not_their_private_account_details(): void
    {
        $host = User::factory()->create();
        $guest = User::factory()->create([
            'name' => 'Grace Guest', 'email' => 'grace@example.test', 'phone' => '+256700000456',
            'metadata' => ['signup_device' => 'private-detail'],
        ]);
        $lodging = Lodging::factory()->create(['host_id' => $host->id, 'status' => 'approved', 'is_available' => true]);
        Booking::factory()->create(['user_id' => $guest->id, 'lodging_id' => $lodging->id]);

        $response = $this->actingAs($host)->getJson('/api/v1/host/bookings')->assertOk()
            ->assertJsonPath('data.0.user.name', 'Grace Guest')
            ->assertJsonPath('data.0.user.email', 'grace@example.test')
            ->assertJsonMissingPath('data.0.user.phone')
            ->assertJsonMissingPath('data.0.user.metadata')
            ->assertJsonMissingPath('data.0.user.permissions')
            ->assertJsonMissingPath('data.0.user.last_login_at');

        $this->assertStringNotContainsString('+256700000456', $response->getContent());
        $this->assertStringNotContainsString('private-detail', $response->getContent());
    }
}
