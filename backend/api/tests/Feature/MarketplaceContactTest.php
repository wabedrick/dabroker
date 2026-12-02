<?php

namespace Tests\Feature;

use App\Models\User;
use App\Services\MarketplaceVerificationService;
use App\Services\OtpService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Tests\TestCase;

class MarketplaceContactTest extends TestCase
{
    use RefreshDatabase;

    public function test_codes_are_single_use_bound_to_account_and_cleared_when_phone_changes(): void
    {
        config(['otp.driver' => 'log', 'otp.hardcoded_code' => null]);
        $user = User::factory()->create(['phone' => '+256700000098']);
        $this->actingAs($user);
        $code = app(OtpService::class)->send($user->phone, 'marketplace_contact_phone_'.$user->id);
        $verify = '/api/v1/marketplace/contact/verify';
        $payload = ['channel' => 'phone', 'code' => $code];
        $other = User::factory()->create();
        $user->update(['phone' => '+256700000097']);
        $other->update(['phone' => '+256700000098']);
        $this->actingAs($other)->postJson($verify, $payload)->assertUnprocessable();
        $other->update(['phone' => '+256700000096']);
        $user->update(['phone' => '+256700000098']);
        $this->actingAs($user)->postJson($verify, $payload)->assertNoContent();
        $this->postJson($verify, $payload)->assertUnprocessable();
        $this->putJson('/api/v1/profile', ['phone' => 'person@example.org'])->assertUnprocessable();
        $this->putJson('/api/v1/profile', ['phone' => '+256700000095'])->assertOk();
        $user->refresh();
        $this->assertNull($user->phone_verified_at);
        $this->assertNull($user->marketplace_phone_proof);
        $this->assertFalse(app(MarketplaceVerificationService::class)->verifiedContact($user, 'phone'));
    }

    public function test_delivery_failure_returns_a_retryable_response_without_proof(): void
    {
        config(['otp.driver' => 'twilio', 'otp.channels.twilio.sid' => 'test',
            'otp.channels.twilio.token' => 'test', 'otp.channels.twilio.from' => '+15555550123']);
        Http::fake(['*' => Http::response([], 503)]);
        $user = User::factory()->create(['phone' => '+256700000098']);
        $this->actingAs($user)->postJson('/api/v1/marketplace/contact/send', ['channel' => 'phone'])
            ->assertServiceUnavailable();
        $request = Http::recorded()->sole()[0];
        $this->assertSame(1, preg_match('/\b(\d{6})\b/', $request['Body'], $match));
        $this->postJson('/api/v1/marketplace/contact/verify', ['channel' => 'phone', 'code' => $match[1]])
            ->assertUnprocessable();
        $this->assertNull($user->fresh()->marketplace_phone_proof);
    }

    public function test_attempt_budget_and_expiry_are_enforced_without_extending_code_lifetime(): void
    {
        config(['otp.driver' => 'log', 'otp.max_attempts' => 2, 'otp.ttl' => 30, 'otp.hardcoded_code' => null]);
        $otp = app(OtpService::class);
        $phone = '+256700000098';
        $purpose = 'marketplace_contact_phone_1';
        $first = $otp->send($phone, $purpose);
        $this->assertFalse($otp->verify($phone, $purpose, '000000'));
        $this->assertFalse($otp->verify($phone, $purpose, '000000'));
        $this->assertFalse($otp->verify($phone, $purpose, $first));
        $second = $otp->send($phone, $purpose);
        $this->travel(29)->seconds();
        $this->assertFalse($otp->verify($phone, $purpose, '000000'));
        $this->travel(2)->seconds();
        $this->assertFalse($otp->verify($phone, $purpose, $second));
    }
}
