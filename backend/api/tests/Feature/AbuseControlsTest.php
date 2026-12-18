<?php

namespace Tests\Feature;

use App\Models\Lodging;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AbuseControlsTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(BasePermissionsSeeder::class);
    }

    /** Spreads attempts over many addresses, as a botnet would, so only the per-account limit applies. */
    private function attemptLogin(string $identifier, string $password, int $attempt)
    {
        return $this->withServerVariables(['REMOTE_ADDR' => '10.0.'.intdiv($attempt, 250).'.'.($attempt % 250 + 1)])
            ->postJson('/api/v1/auth/login', ['identifier' => $identifier, 'password' => $password, 'device_name' => 'test']);
    }

    public function test_account_is_locked_after_repeated_failures_from_many_addresses(): void
    {
        User::factory()->create(['email' => 'target@example.com', 'phone' => '+256700000501']);

        for ($attempt = 0; $attempt < 10; $attempt++) {
            $this->attemptLogin('target@example.com', 'wrong-password', $attempt)->assertStatus(422);
        }

        // Even the right password is refused until the lock expires.
        $this->attemptLogin('TARGET@example.com', 'password', 11)->assertStatus(429);

        $this->travel(16)->minutes();
        $this->attemptLogin('target@example.com', 'password', 12)->assertOk();
    }

    public function test_successful_login_resets_the_failure_count(): void
    {
        User::factory()->create(['email' => 'owner@example.com', 'phone' => '+256700000502']);

        for ($attempt = 0; $attempt < 9; $attempt++) {
            $this->attemptLogin('owner@example.com', 'wrong-password', $attempt)->assertStatus(422);
        }
        $this->attemptLogin('owner@example.com', 'password', 20)->assertOk();
        for ($attempt = 30; $attempt < 39; $attempt++) {
            $this->attemptLogin('owner@example.com', 'wrong-password', $attempt)->assertStatus(422);
        }
        $this->attemptLogin('owner@example.com', 'password', 40)->assertOk();
    }

    public function test_unknown_accounts_get_the_same_failure_message(): void
    {
        $this->attemptLogin('nobody@example.com', 'password', 1)
            ->assertStatus(422)
            ->assertJsonPath('errors.identifier.0', __('auth.failed'));
    }

    public function test_hosts_cannot_rate_their_own_lodging_or_themselves(): void
    {
        $host = User::factory()->create();
        $lodging = Lodging::factory()->create(['host_id' => $host->id]);

        $this->actingAs($host)->postJson('/api/v1/ratings', [
            'rateable_type' => 'lodging', 'rateable_id' => $lodging->public_id, 'rating' => 5,
        ])->assertForbidden();
        $this->actingAs($host)->postJson('/api/v1/ratings', [
            'rateable_type' => 'user', 'rateable_id' => $host->id, 'rating' => 5,
        ])->assertForbidden();

        $guest = User::factory()->create();
        $this->actingAs($guest)->postJson('/api/v1/ratings', [
            'rateable_type' => 'lodging', 'rateable_id' => $lodging->public_id, 'rating' => 4,
        ])->assertOk();
        $this->assertSame(1, $lodging->ratings()->count());
    }
}
