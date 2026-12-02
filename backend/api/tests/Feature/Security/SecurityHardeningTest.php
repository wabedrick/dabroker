<?php

namespace Tests\Feature\Security;

use App\Models\Auction;
use App\Models\Property;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class SecurityHardeningTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(BasePermissionsSeeder::class);
    }

    public function test_security_headers_are_present_on_api_responses(): void
    {
        $response = $this->getJson('/up');

        $response->assertHeader('X-Content-Type-Options', 'nosniff');
        $response->assertHeader('X-Frame-Options', 'DENY');
        $response->assertHeader('X-XSS-Protection', '0');
        $response->assertHeader('Referrer-Policy', 'strict-origin-when-cross-origin');
        $response->assertHeader('Permissions-Policy', 'camera=(), microphone=(), geolocation=()');
    }

    public function test_seller_cannot_bid_on_their_own_auction(): void
    {
        $seller = User::factory()->create();
        $property = Property::factory()->create(['owner_id' => $seller->id, 'status' => 'approved']);

        $auction = Auction::create([
            'public_id' => (string) \Illuminate\Support\Str::uuid(),
            'property_id' => $property->id,
            'seller_id' => $seller->id,
            'start_time' => now()->subHour(),
            'end_time' => now()->addHour(),
            'starting_price' => 50000,
            'status' => 'active',
        ]);

        // Attempt to bid as the seller
        $response = $this->actingAs($seller)->postJson("/api/v1/auctions/{$auction->public_id}/bid", [
            'amount' => 60000,
        ]);

        $response->assertStatus(422)
            ->assertJson(['message' => 'Sellers cannot bid on their own auctions.']);
    }

    public function test_login_returns_consistent_error_to_prevent_user_enumeration(): void
    {
        // 1. Non-existent user
        $responseNonExistent = $this->postJson('/api/v1/auth/login', [
            'identifier' => 'nobody_here@example.com',
            'password' => 'WrongPassword123!',
        ]);

        $responseNonExistent->assertStatus(422)
            ->assertJsonValidationErrors(['identifier']);

        // 2. Existing user with wrong password
        $user = User::factory()->create([
            'email' => 'realuser@example.com',
            'password' => \Illuminate\Support\Facades\Hash::make('CorrectPassword123!'),
        ]);

        $responseWrongPassword = $this->postJson('/api/v1/auth/login', [
            'identifier' => 'realuser@example.com',
            'password' => 'WrongPassword123!',
        ]);

        $responseWrongPassword->assertStatus(422)
            ->assertJsonValidationErrors(['identifier']);

        // Assert both receive the exact same generic error message
        $this->assertSame(
            $responseNonExistent->json('errors.identifier'),
            $responseWrongPassword->json('errors.identifier')
        );
    }
}
