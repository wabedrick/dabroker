<?php

namespace Tests\Feature\Auth;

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

    public function test_email_only_registration_stores_nullable_phone_and_requires_verification(): void
    {
        $payload = $this->registration();
        unset($payload['phone'], $payload['country_code']);
        foreach (['one@example.com', 'two@example.com'] as $email) {
            $this->postJson('/api/v1/auth/register', [...$payload, 'email' => $email])
                ->assertCreated()->assertJsonPath('data.phone', null)->assertJsonPath('data.country_code', null)
                ->assertJsonPath('data.status', 'pending')->assertJsonPath('data.email_verified_at', null);
        }
        $this->assertDatabaseCount('users', 2);
        Mail::assertSent(OtpMail::class, 2);
    }

    public function test_duplicate_email_with_no_phone_reports_only_the_email_error(): void
    {
        User::factory()->create(['email' => 'taken@example.com']);
        $payload = $this->registration();
        unset($payload['phone'], $payload['country_code']);
        $payload['email'] = 'taken@example.com';

        foreach ([[], ['phone' => null, 'country_code' => null], ['phone' => '', 'country_code' => '']] as $contact) {
            $response = $this->postJson('/api/v1/auth/register', [...$payload, ...$contact]);
            $response->assertUnprocessable()->assertJsonValidationErrors('email');
            $this->assertSame(['email'], array_keys($response->json('errors')));
        }

        $this->assertDatabaseCount('users', 1);
        Mail::assertNothingSent();
    }

    public function test_unverified_login_does_not_contact_mail_or_invalidate_the_existing_code(): void
    {
        $user = User::factory()->create(['status' => 'pending', 'email_verified_at' => null]);
        $code = app(OtpService::class)->send($user->email, 'registration');
        $this->mock(\App\Services\OtpChannels\EmailOtpChannel::class)->shouldNotReceive('send');

        $this->postJson('/api/v1/auth/login', ['identifier' => $user->email, 'password' => 'password'])
            ->assertUnprocessable()->assertJsonPath('errors.identifier.0', 'OTP_VERIFICATION_REQUIRED')
            ->assertJsonMissingPath('data.token');

        $this->assertFalse($user->tokens()->exists());
        $this->assertSame('pending', $user->fresh()->status);
        Mail::assertSent(OtpMail::class, 1);
        $this->postJson('/api/v1/auth/email/verify', ['identifier' => $user->email, 'purpose' => 'registration', 'otp' => $code])
            ->assertOk()->assertJsonPath('data.status', 'active');
    }

    public function test_resend_reports_delivery_failure_without_activating_the_account(): void
    {
        $this->mock(\App\Services\OtpChannels\EmailOtpChannel::class)->shouldReceive('send')->once()
            ->andThrow(new \RuntimeException('SMTP connection timed out'));
        $user = User::factory()->create(['status' => 'pending', 'email_verified_at' => null]);
        $this->postJson('/api/v1/auth/email/resend', ['identifier' => $user->email, 'purpose' => 'registration'])
            ->assertStatus(500)->assertJsonPath('message', 'Failed to send OTP. Please try again later.');
        $this->assertSame('pending', $user->fresh()->status);
        $this->assertNull($user->fresh()->email_verified_at);
        $this->assertFalse($user->tokens()->exists());
    }

    public function test_unverified_active_account_cannot_login_or_use_an_existing_token(): void
    {
        $user = User::factory()->create(['status' => 'active', 'email_verified_at' => null]);
        $token = $user->createToken('legacy')->plainTextToken;
        $this->withToken($token)->getJson('/api/v1/profile')->assertForbidden();
        $this->postJson('/api/v1/auth/login', ['identifier' => $user->email, 'password' => 'password'])
            ->assertUnprocessable()->assertJsonPath('errors.identifier.0', 'OTP_VERIFICATION_REQUIRED');
        Mail::assertNothingSent();
        $this->postJson('/api/v1/auth/email/resend', ['identifier' => $user->email, 'purpose' => 'registration'])->assertOk();
        $mail = Mail::sent(OtpMail::class)->sole();
        $this->postJson('/api/v1/auth/email/verify', ['identifier' => $user->email, 'purpose' => 'registration', 'otp' => $mail->code])
            ->assertOk();
        $this->assertNotNull($user->fresh()->email_verified_at);
    }

    public function test_resend_verification_email_is_rate_limited(): void
    {
        $user = User::factory()->create(['status' => 'pending', 'email_verified_at' => null]);
        for ($attempt = 0; $attempt < 3; $attempt++) {
            $this->postJson('/api/v1/auth/email/resend', ['identifier' => $user->email, 'purpose' => 'registration'])->assertOk();
        }
        $this->postJson('/api/v1/auth/email/resend', ['identifier' => $user->email, 'purpose' => 'registration'])->assertTooManyRequests();
        Mail::assertSent(OtpMail::class, 3);
    }

    public function test_email_service_rejects_phone_delivery_and_retired_routes_are_removed(): void
    {
        $this->postJson('/api/v1/auth/resend-otp', [])->assertNotFound();
        $this->postJson('/api/v1/auth/verify-otp', [])->assertNotFound();
        $this->expectException(\InvalidArgumentException::class);
        app(OtpService::class)->send('+256700000001', 'registration');
    }

    public function test_retired_hardcoded_code_cannot_bypass_email_verification(): void
    {
        config(['otp.hardcoded_code' => '123456', 'otp.enabled' => false]);
        $user = User::factory()->create(['status' => 'pending', 'email_verified_at' => null]);
        $this->postJson('/api/v1/auth/email/verify', ['identifier' => $user->email, 'purpose' => 'registration', 'otp' => '123456'])
            ->assertUnprocessable()->assertJsonValidationErrors('otp');
        $this->assertSame('pending', $user->fresh()->status);
        $this->assertNull($user->fresh()->email_verified_at);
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
        $this->postJson('/api/v1/auth/email/verify', [...$verification, 'otp' => '000000'])->assertUnprocessable();
        $this->postJson('/api/v1/auth/email/verify', $verification)
            ->assertOk()->assertJsonPath('data.status', 'active')->assertJsonPath('data.phone_verified_at', null);
        $user = User::where('email', 'new@example.com')->firstOrFail();
        $this->assertNotNull($user->email_verified_at);
        $this->postJson('/api/v1/auth/email/verify', $verification)->assertUnprocessable();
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
        Mail::assertNothingSent();
        $this->postJson('/api/v1/auth/email/resend', ['identifier' => $user->phone, 'purpose' => 'registration'])->assertOk();
        $first = Mail::sent(OtpMail::class)->sole();
        $this->assertTrue($first->hasTo($user->email));
        $this->postJson('/api/v1/auth/email/resend', ['identifier' => $user->phone, 'purpose' => 'registration'])->assertOk();
        $latest = Mail::sent(OtpMail::class)->last();
        $this->assertTrue($latest->hasTo($user->email));
        if ($first->code !== $latest->code) {
            $this->postJson('/api/v1/auth/email/verify', ['identifier' => $user->phone, 'purpose' => 'registration', 'otp' => $first->code])->assertUnprocessable();
        }
        $this->postJson('/api/v1/auth/email/verify', ['identifier' => $user->phone, 'purpose' => 'registration', 'otp' => $latest->code])->assertOk();
        $this->assertNotNull($user->fresh()->email_verified_at);
        $this->assertNull($user->fresh()->phone_verified_at);
        Http::assertNothingSent();
    }

    public function test_old_phone_codes_cannot_activate_an_account(): void
    {
        config(['otp.driver' => 'log']);
        $user = User::factory()->create(['status' => 'pending', 'email_verified_at' => null, 'phone_verified_at' => null]);
        $code = '123456'; // An SMS code from the retired flow has no email cache entry.
        $this->postJson('/api/v1/auth/email/verify', ['identifier' => $user->phone, 'purpose' => 'registration', 'otp' => $code])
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
        $this->postJson('/api/v1/auth/email/verify', ['identifier' => $other->email, 'purpose' => 'registration', 'otp' => $code])->assertUnprocessable();
        $this->travel(config('otp.ttl') + 1)->seconds();
        $this->postJson('/api/v1/auth/email/verify', ['identifier' => $user->email, 'purpose' => 'registration', 'otp' => $code])->assertUnprocessable();
        $this->assertSame('pending', $user->fresh()->status);
    }

    public function test_missing_legacy_email_does_not_fall_back_to_sms(): void
    {
        $user = User::factory()->create(['email' => null, 'status' => 'pending']);
        $this->postJson('/api/v1/auth/login', ['identifier' => $user->phone, 'password' => 'password'])
            ->assertUnprocessable()->assertJsonValidationErrors('identifier');
        $this->postJson('/api/v1/auth/email/resend', ['identifier' => $user->phone, 'purpose' => 'registration'])
            ->assertUnprocessable()->assertJsonValidationErrors('identifier');
        Mail::assertNothingSent();
        Http::assertNothingSent();
    }

    public function test_email_delivery_works_with_the_log_phone_provider(): void
    {
        config(['otp.driver' => 'log']);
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
        $this->app->forgetInstance(OtpService::class);
        $this->postJson('/api/v1/auth/email/resend', ['identifier' => 'new@example.com', 'purpose' => 'registration'])->assertOk();
        Mail::assertSent(OtpMail::class);
    }
}
