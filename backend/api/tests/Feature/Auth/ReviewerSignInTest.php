<?php

namespace Tests\Feature\Auth;

use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Mail;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

/**
 * Google's reviewers use ordinary accounts, which must open again and again
 * without a one-time code. See docs/google-play/REVIEWER_ACCESS.md.
 */
class ReviewerSignInTest extends TestCase
{
    use RefreshDatabase;

    #[DataProvider('publicRoles')]
    public function test_a_confirmed_account_signs_in_repeatedly_without_a_code(string $role): void
    {
        config(['otp.enabled' => true, 'otp.hardcoded_code' => null]);
        Mail::fake();
        $this->seed(BasePermissionsSeeder::class);
        $account = User::factory()->create(['status' => 'active', 'preferred_role' => $role]);
        $account->assignRole('buyer', $role);

        foreach (['203.0.113.10', '198.51.100.20', '192.0.2.30'] as $address) {
            $token = $this->withServerVariables(['REMOTE_ADDR' => $address])->postJson('/api/v1/auth/login', [
                'identifier' => $account->email,
                'password' => 'password',
                'device_name' => 'mobile',
            ])->assertOk()->json('data.token');

            $this->assertNotEmpty($token);
        }

        Mail::assertNothingSent();
        Mail::assertNothingQueued();
    }

    /** @return array<string, array{string}> */
    public static function publicRoles(): array
    {
        return ['guest' => ['buyer'], 'property owner' => ['seller'], 'accommodation host' => ['host']];
    }
}
