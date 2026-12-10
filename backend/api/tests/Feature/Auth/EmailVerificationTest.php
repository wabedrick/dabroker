<?php

namespace Tests\Feature\Auth;

use App\Contracts\OtpChannel;
use App\Mail\OtpMail;
use App\Models\User;
use App\Services\OtpService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Mail;
use Tests\TestCase;

class EmailVerificationTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        config(['otp.enabled' => true, 'otp.hardcoded_code' => null, 'otp.driver' => 'twilio']);
        Mail::fake();
        Http::preventStrayRequests();
    }

    private function registration(): array
    {
        return ['name' => 'Email User', 'email' => 'new@example.com', 'phone' => '+256700000001',
            'country_code' => '+256', 'password' => 'SecurePassword123!', 'password_confirmation' => 'SecurePassword123!'];
    }

    public function test_registration_requires_a_valid_unique_email_even_when_otp_is_disabled(): void
    {
        config(['otp.enabled' => false]);
        User::factory()->create(['email' => 'used@example.com']);
        foreach ([null, '', 'invalid', 'used@example.com'] as $email) {
            $this->postJson('/api/v1/auth/register', [...$this->registration(), 'email' => $email])
                ->assertUnprocessable()->assertJsonValidationErrors('email');
        }
        $payload = $this->registration();
        unset($payload['email']);
        $this->postJson('/api/v1/auth/register', $payload)->assertUnprocessable()->assertJsonValidationErrors('email');
        Mail::assertNothingSent();
    }

    public function test_registration_emails_a_single_use_code_and_verifies_only_email(): void
    {
        $this->postJson('/api/v1/auth/register', $this->registration())
            ->assertCreated()->assertJsonPath('data.status', 'pending');
        $mail = Mail::sent(OtpMail::class)->sole();
        $this->assertTrue($mail->hasTo('new@example.com'));
        $this->assertSame('registration', $mail->purpose);
        $verification = ['identifier' => 'new@example.com', 'purpose' => 'registration', 'otp' => $mail->code];
        $this->postJson('/api/v1/auth/verify-otp', [...$verification, 'otp' => '000000'])->assertUnprocessable();
        $this->postJson('/api/v1/auth/verify-otp', $verification)
            ->assertOk()->assertJsonPath('data.status', 'active')->assertJsonPath('data.phone_verified_at', null);
        $user = User::where('email', 'new@example.com')->firstOrFail();
        $this->assertNotNull($user->email_verified_at);
        $this->postJson('/api/v1/auth/verify-otp', $verification)->assertUnprocessable();
        $this->postJson('/api/v1/auth/login', ['identifier' => $user->phone, 'password' => 'SecurePassword123!'])
            ->assertOk()->assertJsonStructure(['data' => ['token']]);
        Http::assertNothingSent();
    }

    public function test_phone_login_and_resend_use_email_and_invalidate_previous_code(): void
    {
        $user = User::factory()->create(['status' => 'pending', 'email_verified_at' => null, 'phone_verified_at' => null]);
        $this->postJson('/api/v1/auth/login', ['identifier' => $user->phone, 'password' => 'password'])
            ->assertUnprocessable()->assertJsonPath('errors.identifier.0', 'OTP_VERIFICATION_REQUIRED')
            ->assertJsonMissingPath('data.token');
        $first = Mail::sent(OtpMail::class)->sole();
        $this->assertTrue($first->hasTo($user->email));
        $this->postJson('/api/v1/auth/resend-otp', ['identifier' => $user->phone, 'purpose' => 'registration'])->assertOk();
        $latest = Mail::sent(OtpMail::class)->last();
        $this->assertTrue($latest->hasTo($user->email));
        if ($first->code !== $latest->code) {
            $this->postJson('/api/v1/auth/verify-otp', ['identifier' => $user->phone, 'purpose' => 'registration', 'otp' => $first->code])->assertUnprocessable();
        }
        $this->postJson('/api/v1/auth/verify-otp', ['identifier' => $user->phone, 'purpose' => 'registration', 'otp' => $latest->code])->assertOk();
        $this->assertNotNull($user->fresh()->email_verified_at);
        $this->assertNull($user->fresh()->phone_verified_at);
        Http::assertNothingSent();
    }

    public function test_old_phone_codes_cannot_activate_an_account(): void
    {
        config(['otp.driver' => 'log']);
        $user = User::factory()->create(['status' => 'pending', 'email_verified_at' => null, 'phone_verified_at' => null]);
        $code = app(OtpService::class)->send($user->phone, 'registration');
        $this->postJson('/api/v1/auth/verify-otp', ['identifier' => $user->phone, 'purpose' => 'registration', 'otp' => $code])
            ->assertUnprocessable()->assertJsonValidationErrors('otp');
        $this->assertSame('pending', $user->fresh()->status);
    }

    public function test_phone_password_recovery_uses_email_and_revokes_sessions(): void
    {
        $user = User::factory()->create(['status' => 'pending', 'email_verified_at' => null, 'phone_verified_at' => null]);
        $user->createToken('old-session');
        $this->postJson('/api/v1/auth/password/forgot', ['identifier' => $user->phone])->assertOk();
        $mail = Mail::sent(OtpMail::class)->sole();
        $this->assertTrue($mail->hasTo($user->email));
        $this->assertSame('password_reset', $mail->purpose);
        $this->postJson('/api/v1/auth/password/reset', ['identifier' => $user->phone, 'otp' => $mail->code,
            'password' => 'NewPassword123!', 'password_confirmation' => 'NewPassword123!'])->assertOk();
        $this->assertNotNull($user->fresh()->email_verified_at);
        $this->assertNull($user->fresh()->phone_verified_at);
        $this->assertSame('active', $user->fresh()->status);
        $this->assertFalse($user->tokens()->exists());
        Http::assertNothingSent();
    }

    public function test_expired_and_other_account_codes_are_rejected(): void
    {
        $user = User::factory()->create(['status' => 'pending', 'email_verified_at' => null, 'phone_verified_at' => null]);
        $other = User::factory()->create(['status' => 'pending', 'email_verified_at' => null, 'phone_verified_at' => null]);
        $code = app(OtpService::class)->send($user->email, 'registration');
        $this->postJson('/api/v1/auth/verify-otp', ['identifier' => $other->email, 'purpose' => 'registration', 'otp' => $code])->assertUnprocessable();
        $this->travel(config('otp.ttl') + 1)->seconds();
        $this->postJson('/api/v1/auth/verify-otp', ['identifier' => $user->email, 'purpose' => 'registration', 'otp' => $code])->assertUnprocessable();
        $this->assertSame('pending', $user->fresh()->status);
    }

    public function test_missing_legacy_email_does_not_fall_back_to_sms(): void
    {
        $user = User::factory()->create(['email' => null, 'status' => 'pending']);
        $this->postJson('/api/v1/auth/login', ['identifier' => $user->phone, 'password' => 'password'])
            ->assertUnprocessable()->assertJsonValidationErrors('identifier');
        $this->postJson('/api/v1/auth/resend-otp', ['identifier' => $user->phone, 'purpose' => 'registration'])
            ->assertUnprocessable()->assertJsonValidationErrors('identifier');
        Mail::assertNothingSent();
        Http::assertNothingSent();
    }

    public function test_email_delivery_works_with_the_log_phone_provider(): void
    {
        config(['otp.driver' => 'log']);
        $this->mock(OtpChannel::class)->shouldNotReceive('send');
        app(OtpService::class)->send('mail@example.com', 'registration');
        Mail::assertSent(OtpMail::class, fn ($mail) => $mail->hasTo('mail@example.com'));
    }

    public function test_delivery_failure_keeps_account_pending_and_allows_resend(): void
    {
        $channel = \Mockery::mock(\App\Services\OtpChannels\EmailOtpChannel::class);
        $channel->shouldReceive('send')->once()->andThrow(new \RuntimeException('Delivery unavailable'));
        $this->app->bind(\App\Services\OtpChannels\EmailOtpChannel::class, fn () => $channel);
        $this->postJson('/api/v1/auth/register', $this->registration())
            ->assertCreated()->assertJsonPath('data.status', 'pending');
        $this->app->bind(\App\Services\OtpChannels\EmailOtpChannel::class, fn () => new \App\Services\OtpChannels\EmailOtpChannel);
        $this->postJson('/api/v1/auth/resend-otp', ['identifier' => 'new@example.com', 'purpose' => 'registration'])->assertOk();
        Mail::assertSent(OtpMail::class);
    }
}
