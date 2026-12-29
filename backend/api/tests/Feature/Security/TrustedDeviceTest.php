<?php

namespace Tests\Feature\Security;

use App\Mail\OtpMail;
use App\Models\TrustedDevice;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Routing\Middleware\ThrottleRequests;
use Illuminate\Support\Facades\Mail;
use Illuminate\Testing\TestResponse;
use PHPUnit\Framework\Attributes\DataProvider;
use Spatie\Permission\Models\Role;
use Tests\TestCase;

class TrustedDeviceTest extends TestCase
{
    use RefreshDatabase;

    private const PASSWORD = 'right-password';

    protected function setUp(): void
    {
        parent::setUp();
        Mail::fake();
        $this->withoutMiddleware(ThrottleRequests::class);
    }

    private function administrator(): User
    {
        $user = User::factory()->create(['password' => self::PASSWORD]);
        $user->assignRole(Role::findOrCreate('super_admin', 'web'));

        return $user;
    }

    /** @param  array<string, mixed>  $extra */
    private function signIn(User $user, array $extra = [], string $password = self::PASSWORD): TestResponse
    {
        return $this->postJson('/api/v1/auth/login', ['identifier' => $user->email, 'password' => $password, ...$extra]);
    }

    /** @param  array<string, mixed>  $extra */
    private function signInWithCode(User $user, array $extra = []): TestResponse
    {
        $this->signIn($user)->assertUnprocessable()->assertJsonPath('errors.otp.0', 'LOGIN_CODE_REQUIRED');

        return $this->signIn($user, ['otp' => Mail::sent(OtpMail::class)->last()->code, ...$extra])->assertOk();
    }

    private function trustedToken(User $user): string
    {
        return $this->signInWithCode($user, ['trust_device' => true])->json('data.trusted_device_token');
    }

    public function test_a_trusted_device_skips_the_code_for_seven_days(): void
    {
        $admin = $this->administrator();
        $token = $this->trustedToken($admin);
        $this->assertDatabaseMissing('trusted_devices', ['token_hash' => $token]);
        $known = ['trusted_device_token' => $token];

        $this->travel(6)->days();
        $this->signIn($admin, $known)->assertOk()->assertJsonMissingPath('data.trusted_device_token');
        $this->assertNotNull(TrustedDevice::sole()->last_used_at);
        Mail::assertSentCount(1);

        // Using the device does not extend the seven days.
        $this->travel(25)->hours();
        $this->signIn($admin, $known)->assertUnprocessable()->assertJsonPath('errors.otp.0', 'LOGIN_CODE_REQUIRED');
    }

    public function test_trust_is_given_only_when_asked_for_with_a_correct_code(): void
    {
        $admin = $this->administrator();
        $this->signIn($admin, ['trust_device' => true])->assertUnprocessable();
        $wrong = Mail::sent(OtpMail::class)->last()->code === '111111' ? '222222' : '111111';
        $this->signIn($admin, ['trust_device' => true, 'otp' => $wrong])->assertUnprocessable();
        $this->signInWithCode($admin)->assertJsonMissingPath('data.trusted_device_token');

        // Accounts that need no code cannot collect trust, nor can anyone while codes are off.
        $this->signIn(User::factory()->create(['password' => self::PASSWORD]), ['trust_device' => true, 'otp' => '123456'])->assertOk();
        config(['otp.admin_login_code' => false]);
        $this->signIn($admin, ['trust_device' => true, 'otp' => '123456'])->assertOk();
        $this->assertDatabaseCount('trusted_devices', 0);
    }

    public function test_a_trusted_device_still_needs_the_password_and_works_for_one_account(): void
    {
        $admin = $this->administrator();
        $known = ['trusted_device_token' => $this->trustedToken($admin)];
        $this->signIn($admin, $known, 'wrong-password')->assertUnprocessable()->assertJsonValidationErrors('identifier');
        $this->signIn($this->administrator(), $known)->assertJsonPath('errors.otp.0', 'LOGIN_CODE_REQUIRED');
        $this->signIn($admin, ['trusted_device_token' => str_repeat('a', 64)])->assertJsonPath('errors.otp.0', 'LOGIN_CODE_REQUIRED');
    }

    /** @return array<string, array{array<string, string>}> */
    public static function accountChanges(): array
    {
        return ['password' => [['password' => 'another-password']], 'email' => [['email' => 'moved@example.test']], 'status' => [['status' => 'banned']]];
    }

    /** @param  array<string, string>  $change */
    #[DataProvider('accountChanges')]
    public function test_changing_the_account_cancels_its_trusted_devices(array $change): void
    {
        $admin = $this->administrator();
        $this->trustedToken($admin);
        $admin->refresh()->update(['name' => 'New name']);
        $this->assertDatabaseCount('trusted_devices', 1);
        $admin->update($change);
        $this->assertDatabaseCount('trusted_devices', 0);
    }

    public function test_turning_the_choice_off_ignores_devices_trusted_earlier(): void
    {
        $admin = $this->administrator();
        $token = $this->trustedToken($admin);
        config(['otp.admin_trusted_device_days' => 0]);
        $this->signIn($admin, ['trusted_device_token' => $token])->assertUnprocessable();
        $this->signInWithCode($admin, ['trust_device' => true])->assertJsonMissingPath('data.trusted_device_token');
    }

    public function test_a_browser_keeps_its_trust_in_a_cookie_scripts_cannot_read(): void
    {
        config(['sanctum.stateful' => ['localhost:5173']]);
        $this->withHeaders(['Origin' => 'http://localhost:5173', 'X-Broker-Client' => 'web']);
        $admin = $this->administrator();
        $response = $this->signInWithCode($admin, ['trust_device' => true])->assertJsonMissingPath('data.trusted_device_token');
        $cookie = $response->getCookie('dabroker_trusted_device');
        $this->assertTrue($cookie->isHttpOnly());
        $this->assertSame('strict', $cookie->getSameSite());
        $this->assertSame('/api/v1/auth', $cookie->getPath());

        // The secret counts only as a cookie: a browser cannot send it in the form.
        $this->signIn($admin, ['trusted_device_token' => $cookie->getValue()])->assertUnprocessable();
        $this->withCredentials()->withCookie('dabroker_trusted_device', $cookie->getValue());
        $this->signIn($admin)->assertOk();
    }
}
