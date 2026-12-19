<?php

namespace Tests\Feature\Security;

use App\Models\Booking;
use App\Models\Lodging;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

/** A host sees who booked and how to email them, not the rest of the guest's account. */
class BookingGuestPrivacyTest extends TestCase
{
    use RefreshDatabase;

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
