<?php

namespace Tests\Feature;

use App\Mail\OtpMail;
use App\Models\User;
use App\Services\MarketplaceVerificationService;
use App\Services\OtpChannels\EmailOtpChannel;
use App\Services\OtpService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Mail;
use Tests\TestCase;

class MarketplaceContactTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        Mail::fake();
        Http::preventStrayRequests();
    }

    public function test_email_codes_are_single_use_bound_to_account_and_cleared_when_email_changes(): void
    {
        $user = User::factory()->create(['phone' => null]);
        $code = app(OtpService::class)->send($user->email, 'marketplace_contact_email_'.$user->id);
        $verify = '/api/v1/marketplace/contact/verify';
        $payload = ['channel' => 'email', 'code' => $code];
        $other = User::factory()->create();
        $this->actingAs($other)->postJson($verify, $payload)->assertUnprocessable();
        $this->actingAs($user)->postJson($verify, $payload)->assertNoContent();
        $this->postJson($verify, $payload)->assertUnprocessable();
        $user->refresh();
        $this->assertNotNull($user->marketplace_email_proof);
        $user->update(['email' => 'changed@example.com']);
        $this->assertNull($user->email_verified_at);
        $this->assertNull($user->marketplace_email_proof);
        $this->assertFalse(app(MarketplaceVerificationService::class)->verifiedContact($user, 'email'));
        $this->postJson('/api/v1/marketplace/contact/send', ['channel' => 'email'])->assertForbidden();
    }

    public function test_phone_verification_is_retired(): void
    {
        $user = User::factory()->create();
        $this->actingAs($user)->postJson('/api/v1/marketplace/contact/send', ['channel' => 'phone'])
            ->assertUnprocessable()->assertJsonValidationErrors('channel');
        $this->postJson('/api/v1/marketplace/contact/verify', ['channel' => 'phone', 'code' => '123456'])
            ->assertUnprocessable()->assertJsonValidationErrors('channel');
        Mail::assertNothingSent();
        Http::assertNothingSent();
    }

    public function test_delivery_failure_returns_a_retryable_response_without_proof(): void
    {
        $this->mock(EmailOtpChannel::class)->shouldReceive('send')->once()->andThrow(new \RuntimeException('Mail unavailable'));
        $user = User::factory()->create(['marketplace_email_proof' => null]);
        $this->actingAs($user)->postJson('/api/v1/marketplace/contact/send', ['channel' => 'email'])
            ->assertServiceUnavailable();
        $this->assertNull($user->fresh()->marketplace_email_proof);
    }

    public function test_attempt_budget_and_expiry_are_enforced_without_extending_code_lifetime(): void
    {
        config(['otp.max_attempts' => 2, 'otp.ttl' => 30]);
        $otp = app(OtpService::class);
        $email = 'contact@example.com';
        $purpose = 'marketplace_contact_email_1';
        $first = $otp->send($email, $purpose);
        $this->assertFalse($otp->verify($email, $purpose, '000000'));
        $this->assertFalse($otp->verify($email, $purpose, '000000'));
        $this->assertFalse($otp->verify($email, $purpose, $first));
        $second = $otp->send($email, $purpose);
        $this->travel(29)->seconds();
        $this->assertFalse($otp->verify($email, $purpose, '000000'));
        $this->travel(2)->seconds();
        $this->assertFalse($otp->verify($email, $purpose, $second));
    }
}
