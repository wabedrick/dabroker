<?php

namespace Tests\Feature\Security;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

/**
 * Browsing is limited per account when signed in and per IP address for guests,
 * so many customers behind one carrier address do not share a signed-in limit.
 */
class BrowseRateLimitTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        config(['marketplace.browse_per_minute_guest' => 3, 'marketplace.browse_per_minute_user' => 2]);
    }

    public function test_guests_are_limited_per_address_across_every_browse_endpoint(): void
    {
        $first = $this->withServerVariables(['REMOTE_ADDR' => '198.51.100.7']);
        $first->getJson('/api/v1/properties')->assertOk();
        $first->getJson('/api/v1/lodgings')->assertOk();
        $first->getJson('/api/v1/auctions')->assertOk();
        $first->getJson('/api/v1/properties')->assertStatus(429)->assertHeader('Retry-After');

        $this->withServerVariables(['REMOTE_ADDR' => '198.51.100.8'])
            ->getJson('/api/v1/properties')->assertOk();
    }

    public function test_signed_in_people_on_one_address_each_have_their_own_limit(): void
    {
        $shared = ['REMOTE_ADDR' => '198.51.100.9'];
        Sanctum::actingAs(User::factory()->create());
        $this->withServerVariables($shared)->getJson('/api/v1/properties')->assertOk();
        $this->withServerVariables($shared)->getJson('/api/v1/lodgings')->assertOk();
        $this->withServerVariables($shared)->getJson('/api/v1/properties')->assertStatus(429);

        Sanctum::actingAs(User::factory()->create());
        $this->withServerVariables($shared)->getJson('/api/v1/properties')->assertOk();
    }

    public function test_the_limits_are_generous_by_default(): void
    {
        $this->refreshApplication();

        $this->assertSame(240, config('marketplace.browse_per_minute_user'));
        $this->assertSame(600, config('marketplace.browse_per_minute_guest'));
    }
}
