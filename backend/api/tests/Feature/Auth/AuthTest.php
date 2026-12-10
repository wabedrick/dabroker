<?php

namespace Tests\Feature\Auth;

use App\Models\User;
use App\Services\OtpService;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class AuthTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        config(['otp.enabled' => true, 'otp.hardcoded_code' => null]);
        \Illuminate\Support\Facades\Mail::fake();
        $this->seed(BasePermissionsSeeder::class);
        $this->app->instance(
            \Illuminate\Cache\RateLimiter::class,
            new \Illuminate\Cache\RateLimiter($this->app->make('cache.store'))
        );
    }

    public function test_user_can_register_and_receives_pending_status(): void
    {
        $payload = [
            'name' => 'Alice Agent',
            'email' => 'alice@example.com',
            'phone' => '+256700000001',
            'country_code' => '+256',
            'password' => 'SuperSecure#123',
            'password_confirmation' => 'SuperSecure#123',
            'preferred_role' => 'buyer',
        ];

        $response = $this->postJson('/api/v1/auth/register', $payload);

        $response->assertCreated()
            ->assertJsonPath('data.status', 'pending')
            ->assertJsonPath('data.preferred_role', 'buyer');

        $this->assertDatabaseHas('users', [
            'email' => 'alice@example.com',
            'status' => 'pending',
        ]);
    }

    public function test_registration_requires_email_verification_even_with_old_bypass_flag(): void
    {
        config()->set('otp.enabled', false);

        $payload = [
            'name' => 'Bob Builder',
            'email' => 'bob@example.com',
            'phone' => '+256700000099',
            'country_code' => '+256',
            'password' => 'SuperSecure#123',
            'password_confirmation' => 'SuperSecure#123',
            'preferred_role' => 'buyer',
        ];

        $response = $this->postJson('/api/v1/auth/register', $payload);

        $response->assertCreated()
            ->assertJsonPath('data.status', 'pending')
            ->assertJsonPath('data.phone_verified_at', null)
            ->assertJsonPath('data.email_verified_at', null);

        $this->assertDatabaseHas('users', [
            'email' => 'bob@example.com',
            'status' => 'pending',
        ]);
    }

    public function test_user_can_register_when_roles_table_is_initially_empty(): void
    {
        \Spatie\Permission\Models\Role::query()->delete();
        \Spatie\Permission\Models\Permission::query()->delete();
        app(\Spatie\Permission\PermissionRegistrar::class)->forgetCachedPermissions();

        $response = $this->postJson('/api/v1/auth/register', [
            'name' => 'Host User',
            'email' => 'host.unseeded@example.com',
            'phone' => '+256700000123',
            'country_code' => '+256',
            'password' => 'SuperSecure#123',
            'password_confirmation' => 'SuperSecure#123',
            'preferred_role' => 'host',
        ]);

        $response->assertCreated()
            ->assertJsonPath('data.preferred_role', 'host');

        $user = User::where('email', 'host.unseeded@example.com')->firstOrFail();
        $this->assertTrue($user->hasRole('buyer'));
        $this->assertTrue($user->hasRole('host'));
    }

    public function test_user_can_login_with_email(): void
    {
        $user = User::factory()->create([
            'email' => 'agent@example.com',
            'phone' => '+256700000010',
            'preferred_role' => 'buyer',
        ]);

        $user->assignRole('buyer');

        $response = $this->postJson('/api/v1/auth/login', [
            'identifier' => 'agent@example.com',
            'password' => 'password',
            'device_name' => 'pixel',
        ]);

        $response->assertOk()
            ->assertJsonStructure(['data' => ['token', 'user' => ['id', 'email']]]);

        $this->assertNotNull($user->fresh()->last_login_at);
    }

    public function test_pending_user_cannot_bypass_verification_with_old_disabled_flag(): void
    {
        config()->set('otp.enabled', false);

        $user = User::factory()->create([
            'email' => 'pending@example.com',
            'phone' => '+256700000011',
            'status' => 'pending',
        ]);

        $user->assignRole('buyer');

        $response = $this->postJson('/api/v1/auth/login', [
            'identifier' => 'pending@example.com',
            'password' => 'password',
            'device_name' => 'pixel',
        ]);

        $response->assertUnprocessable()->assertJsonPath('errors.identifier.0', 'OTP_VERIFICATION_REQUIRED');
        $this->assertSame('pending', $user->fresh()->status);
        $this->assertFalse($user->tokens()->exists());
    }

    public function test_user_can_request_password_reset_otp(): void
    {
        $user = User::factory()->create([
            'email' => 'reset@example.com',
            'phone' => '+256700000020',
        ]);

        $response = $this->postJson('/api/v1/auth/password/forgot', [
            'identifier' => 'reset@example.com',
        ]);

        $response->assertOk()
            ->assertJson(['message' => 'Verification code sent to your account email.']);
    }

    public function test_user_can_resend_registration_otp(): void
    {
        config()->set('otp.enabled', true);
        config(['otp.driver' => 'log']);

        $user = User::factory()->create([
            'email' => 'pending@example.com',
            'phone' => '+256700000021',
            'status' => 'pending',
        ]);

        $response = $this->postJson('/api/v1/auth/email/resend', [
            'identifier' => $user->email,
            'purpose' => 'registration',
        ]);

        $response->assertOk()
            ->assertJson(['message' => 'OTP resent successfully.']);
        \Illuminate\Support\Facades\Mail::assertSent(\App\Mail\OtpMail::class, fn ($mail) => $mail->hasTo($user->email));

    }

    public function test_resend_email_ignores_old_disabled_flag(): void
    {
        config()->set('otp.enabled', false);

        $user = User::factory()->create([
            'email' => 'noop@example.com',
            'phone' => '+256700000022',
            'status' => 'pending',
        ]);

        $response = $this->postJson('/api/v1/auth/email/resend', [
            'identifier' => $user->email,
            'purpose' => 'registration',
        ]);

        $response->assertOk()
            ->assertJson(['message' => 'OTP resent successfully.']);
        \Illuminate\Support\Facades\Mail::assertSent(\App\Mail\OtpMail::class);

        $response->assertJsonMissingPath('data');
        $this->assertSame('pending', $user->fresh()->status);
    }

    public function test_resend_otp_requires_existing_user(): void
    {
        $response = $this->postJson('/api/v1/auth/email/resend', [
            'identifier' => 'unknown@example.com',
            'purpose' => 'registration',
        ]);

        $response->assertStatus(422)
            ->assertJsonValidationErrors(['identifier']);
    }

    public function test_user_can_reset_password_with_valid_otp(): void
    {
        $user = User::factory()->create([
            'email' => 'recover@example.com',
            'phone' => '+256700000030',
            'password' => Hash::make('OldPassword#123'),
        ]);

        $otp = app(OtpService::class)->send('recover@example.com', 'password_reset');

        $response = $this->postJson('/api/v1/auth/password/reset', [
            'identifier' => 'recover@example.com',
            'otp' => $otp,
            'password' => 'NewPassword#456',
            'password_confirmation' => 'NewPassword#456',
        ]);

        $response->assertOk()
            ->assertJson(['message' => 'Password reset successful.']);

        $this->assertTrue(Hash::check('NewPassword#456', $user->fresh()->password));
    }
    public function test_browser_sign_in_creates_a_session_without_issuing_a_token(): void
    {
        config(['sanctum.stateful' => ['localhost:5173']]);
        $user = \App\Models\User::factory()->create([
            'password' => \Illuminate\Support\Facades\Hash::make('valid-password'),
        ]);

        $this->withHeaders(['Origin' => 'http://localhost:5173', 'X-Broker-Client' => 'web'])
            ->postJson('/api/v1/auth/login', ['identifier' => $user->email, 'password' => 'valid-password'])
            ->assertOk()->assertCookie(config('session.cookie'))->assertJsonMissingPath('data.token');
        $this->assertAuthenticatedAs($user, 'web');
        $this->assertFalse($user->tokens()->exists());

        $this->postJson('/api/v1/auth/logout')->assertOk();
        $this->assertGuest('web');
    }
}
