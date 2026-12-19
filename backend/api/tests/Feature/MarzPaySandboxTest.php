<?php

namespace Tests\Feature;

use App\Models\MarketplaceFeatureFlag;
use App\Models\MarketplacePaymentIntent;
use App\Models\MarketplaceSubscription;
use App\Models\MarzPaySandboxCheckout;
use App\Models\User;
use App\Services\MarketplaceEntitlements;
use Database\Seeders\UgandaMarketplaceSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class MarzPaySandboxTest extends TestCase
{
    use RefreshDatabase;

    private const CREATE = '/api/v1/marketplace/marzpay-sandbox/subscription-checkouts';

    private const CALLBACK = '/api/v1/marketplace/webhooks/marzpay-sandbox';

    private const BASE = 'https://wallet.wearemarz.com/api/v1/collect-money';

    private User $owner;

    private string $key;

    private string $transaction;

    protected function setUp(): void
    {
        parent::setUp();
        Http::preventStrayRequests();
        $this->seed(UgandaMarketplaceSeeder::class);
        config(['marketplace.sandbox_billing' => true, 'marzpay.sandbox_enabled' => true,
            'marzpay.sandbox_account_confirmed' => true, 'marzpay.api_key' => 'test-key',
            'marzpay.api_secret' => 'test-secret', 'marzpay.webhook_secret' => 'test-signing-secret',
            'marzpay.callback_url' => 'https://sandbox.example.test'.self::CALLBACK]);
        MarketplaceFeatureFlag::create(['scope' => 'UG', 'feature' => 'subscription_purchases', 'enabled' => true]);
        $this->owner = User::factory()->create()->fresh();
        $this->actingAs($this->owner, 'sanctum');
        $this->key = (string) Str::uuid();
        $this->transaction = (string) Str::uuid();
    }

    private function payload(array $extra = []): array
    {
        return ['country' => 'UG', 'plan' => 'owner-plus', 'interval' => 'monthly',
            'idempotency_key' => $this->key, 'phone_number' => '+256712345678', ...$extra];
    }

    private function providerData(string $reference, string $status = 'completed'): array
    {
        return ['status' => 'success', 'data' => [
            'transaction' => ['uuid' => $this->transaction, 'reference' => $reference, 'status' => $status,
                'amount' => ['raw' => 10000, 'currency' => 'UGX']],
            'collection' => ['amount' => ['raw' => 10000, 'currency' => 'UGX'], 'mode' => 'sandbox'],
        ]];
    }

    private function fakeProvider(array $verificationChanges = []): void
    {
        Http::fake(function (Request $request) use ($verificationChanges) {
            $reference = $request->method() === 'POST' ? $request['reference'] : (MarzPaySandboxCheckout::where('transaction_uuid', basename($request->url()))->first() ?? MarzPaySandboxCheckout::latest('id')->firstOrFail())->merchant_reference;
            $body = $this->providerData($reference, $request->method() === 'POST' ? 'sandbox' : 'completed');
            if ($request->method() === 'GET') {
                $body = array_replace_recursive($body, $verificationChanges);
            }

            return Http::response($body, $request->method() === 'POST' ? 201 : 200);
        });
    }

    private function verify(string $id, array $data = [])
    {
        return $this->postJson('/api/v1/marketplace/marzpay-sandbox/payments/'.$id.'/verify', $data);
    }

    private function event(array $extra = [], ?string $timestamp = null, bool $signed = true)
    {
        $checkout = MarzPaySandboxCheckout::firstOrFail();
        $body = $this->providerData($checkout->merchant_reference)['data'];
        $body = array_replace_recursive(['event_type' => 'collection.completed', ...$body], $extra);
        $json = json_encode($body);
        $timestamp ??= (string) now()->timestamp;
        $signature = 'v1='.hash_hmac('sha256', $timestamp.'.'.$json, 'test-signing-secret');

        return $this->call('POST', self::CALLBACK, [], [], [], [
            'CONTENT_TYPE' => 'application/json', 'HTTP_ACCEPT' => 'application/json',
            'HTTP_X_MARZPAY_TIMESTAMP' => $timestamp, 'HTTP_X_MARZPAY_SIGNATURE' => $signed ? $signature : 'invalid',
        ], $json);
    }

    public function test_server_priced_collection_is_submitted_once_without_granting_access_or_saving_the_phone(): void
    {
        $this->fakeProvider();
        $id = $this->postJson(self::CREATE, $this->payload(['amount_minor' => 1, 'status' => 'paid']))
            ->assertCreated()->assertJsonPath('data.status', 'pending')->assertJsonPath('data.sandbox', true)
            ->assertJsonPath('data.amount_minor', 10000)->assertJsonPath('data.request_state', 'submitted')->json('data.public_id');
        $this->postJson(self::CREATE, $this->payload())->assertOk()->assertJsonPath('data.public_id', $id);
        $this->assertSame(3, app(MarketplaceEntitlements::class)->listingLimit('UG', null, $this->owner->id));
        Http::assertSentCount(1);
        Http::assertSent(fn (Request $request) => $request->url() === self::BASE && $request->method() === 'POST'
            && $request['amount'] === 10000 && $request['country'] === 'UG' && $request['phone_number'] === '+256712345678'
            && preg_match('/^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/', $request['reference'])
            && ! isset($request['network']));
        $checkout = MarzPaySandboxCheckout::firstOrFail();
        $this->assertNotSame('+256712345678', $checkout->phone_hash);
        $this->assertStringNotContainsString('+256712345678', json_encode(MarketplacePaymentIntent::firstOrFail()->snapshot));
        $this->getJson('/api/v1/marketplace/payments/'.$id)->assertJsonPath('data.sandbox', true)->assertJsonPath('data.can_cancel', false);
    }

    public function test_independent_status_verification_activates_once_and_rejects_another_account(): void
    {
        $this->fakeProvider();
        $id = $this->postJson(self::CREATE, $this->payload())->assertCreated()->json('data.public_id');
        $this->actingAs(User::factory()->create(), 'sanctum');
        $this->verify($id)->assertForbidden();
        Http::assertSentCount(1);
        $this->actingAs($this->owner, 'sanctum');
        $this->verify($id)->assertOk()->assertJsonPath('data.status', 'paid');
        $end = MarketplaceSubscription::firstOrFail()->ends_at;
        $this->verify($id)->assertOk();
        $this->assertTrue(MarketplaceSubscription::firstOrFail()->ends_at->equalTo($end));
        $this->assertSame(10, app(MarketplaceEntitlements::class)->listingLimit('UG', null, $this->owner->id));
        $this->assertDatabaseCount('moderation_logs', 1);
    }

    public function test_signed_callbacks_are_independently_verified_and_replayed_only_once(): void
    {
        $this->fakeProvider();
        $this->postJson(self::CREATE, $this->payload())->assertCreated();
        $this->event(signed: false)->assertUnauthorized();
        $this->event(timestamp: (string) now()->subMinutes(6)->timestamp)->assertUnauthorized();
        $this->event(['event_type' => 'not-an-event'], signed: false)->assertUnauthorized();
        Http::assertSentCount(1);
        $this->event()->assertOk();
        $this->event()->assertOk();
        $this->assertDatabaseCount('marketplace_payment_events', 1);
        $this->assertDatabaseCount('moderation_logs', 1);
        $this->assertDatabaseHas('marketplace_subscriptions', ['status' => 'active']);
    }

    public function test_callback_amount_mode_and_status_must_match_before_any_provider_lookup(): void
    {
        $this->fakeProvider();
        $this->postJson(self::CREATE, $this->payload())->assertCreated();
        $this->event(['transaction' => ['amount' => ['raw' => 500]]])->assertConflict();
        $this->event(['collection' => ['mode' => 'live']])->assertUnprocessable();
        $this->event(['transaction' => ['status' => 'failed']])->assertConflict();
        Http::assertSentCount(1);
        $this->assertDatabaseHas('marketplace_subscriptions', ['status' => 'pending']);
    }

    public static function verificationMismatches(): array
    {
        return [
            'live response' => [['data' => ['collection' => ['mode' => 'live']]]],
            'wrong reference' => [['data' => ['transaction' => ['reference' => '00000000-0000-4000-8000-000000000000']]]],
            'wrong transaction' => [['data' => ['transaction' => ['uuid' => '00000000-0000-4000-8000-000000000000']]]],
            'wrong amount' => [['data' => ['transaction' => ['amount' => ['raw' => 9999]]]]],
            'wrong currency' => [['data' => ['transaction' => ['amount' => ['currency' => 'USD']]]]],
            'net amount instead of gross' => [['data' => ['collection' => ['amount' => ['raw' => 9700]]]]],
            'unknown status' => [['data' => ['transaction' => ['status' => 'success']]]],
        ];
    }

    #[DataProvider('verificationMismatches')]
    public function test_mismatched_provider_responses_never_activate(array $changes): void
    {
        $this->fakeProvider($changes);
        $id = $this->postJson(self::CREATE, $this->payload())->assertCreated()->json('data.public_id');
        $this->verify($id)->assertConflict();
        $this->assertDatabaseHas('marketplace_subscriptions', ['status' => 'pending']);
        $this->assertDatabaseHas('marketplace_payment_intents', ['status' => 'pending']);
    }

    public function test_pending_provider_status_cannot_be_promoted_by_a_completed_callback(): void
    {
        $this->fakeProvider(['data' => ['transaction' => ['status' => 'processing']]]);
        $id = $this->postJson(self::CREATE, $this->payload())->assertCreated()->json('data.public_id');
        $this->verify($id)->assertOk()->assertJsonPath('data.status', 'pending');
        $this->event()->assertConflict();
        $this->assertDatabaseCount('marketplace_payment_events', 0);
        $this->assertDatabaseHas('marketplace_subscriptions', ['status' => 'pending']);
    }

    public function test_timeout_is_never_resent_and_a_signed_callback_can_recover_the_reference(): void
    {
        $posts = 0;
        Http::fake(function (Request $request) use (&$posts) {
            if ($request->method() === 'POST') {
                $posts++;
                throw new ConnectionException('simulated timeout');
            }

            return Http::response($this->providerData(MarzPaySandboxCheckout::firstOrFail()->merchant_reference));
        });
        $this->postJson(self::CREATE, $this->payload())->assertStatus(503);
        $id = $this->postJson(self::CREATE, $this->payload())->assertOk()->assertJsonPath('data.request_state', 'unknown')->json('data.public_id');
        $this->verify($id)->assertConflict();
        $this->assertSame(1, $posts);
        $this->event()->assertOk();
        $this->assertDatabaseHas('marketplace_payment_intents', ['public_id' => $id, 'status' => 'paid', 'provider_reference' => $this->transaction]);
        $this->postJson(self::CREATE, $this->payload())->assertOk()->assertJsonPath('data.status', 'paid');
        $this->assertSame(1, $posts);
    }

    public function test_live_initiation_response_is_rejected_and_never_retried(): void
    {
        Http::fake(function (Request $request) {
            $body = $this->providerData($request['reference']);
            $body['data']['collection']['mode'] = 'live';

            return Http::response($body);
        });
        $this->postJson(self::CREATE, $this->payload())->assertStatus(502);
        $this->postJson(self::CREATE, $this->payload())->assertOk()->assertJsonPath('data.request_state', 'unknown');
        Http::assertSentCount(1);
        $this->assertDatabaseHas('marketplace_subscriptions', ['status' => 'pending']);
    }

    public function test_retry_keys_cannot_change_phone_plan_or_provider(): void
    {
        $this->fakeProvider();
        $this->postJson(self::CREATE, $this->payload())->assertCreated();
        $this->postJson(self::CREATE, $this->payload(['phone_number' => '+256752345678']))->assertConflict();
        $this->postJson(self::CREATE, $this->payload(['plan' => 'enterprise']))->assertConflict();
        $this->postJson('/api/v1/marketplace/subscription-checkouts', $this->payload())->assertConflict();
        Http::assertSentCount(1);
        $this->assertDatabaseCount('marketplace_payment_intents', 1);
    }

    public function test_disabled_flags_missing_credentials_and_production_block_all_network_calls(): void
    {
        $this->fakeProvider();
        foreach (['marzpay.sandbox_enabled', 'marzpay.sandbox_account_confirmed', 'marketplace.sandbox_billing'] as $flag) {
            config([$flag => false]);
            $this->postJson(self::CREATE, $this->payload())->assertConflict();
            config([$flag => true]);
        }
        config(['marzpay.api_secret' => null]);
        $this->postJson(self::CREATE, $this->payload())->assertStatus(503);
        config(['marzpay.api_secret' => 'test-secret', 'marzpay.callback_url' => 'http://example.test']);
        $this->postJson(self::CREATE, $this->payload())->assertStatus(503);
        config(['marzpay.callback_url' => 'https://sandbox.example.test'.self::CALLBACK]);
        $this->app->detectEnvironment(fn () => 'production');
        $this->postJson(self::CREATE, $this->payload())->assertConflict();
        $this->postJson(self::CALLBACK)->assertConflict();
        Http::assertNothingSent();
        $this->assertDatabaseCount('marketplace_payment_intents', 0);
    }

    public function test_invalid_phone_disabled_market_and_unsupported_amount_do_not_create_records(): void
    {
        $this->fakeProvider();
        $this->postJson(self::CREATE, $this->payload(['phone_number' => '0712345678']))->assertUnprocessable();
        MarketplaceFeatureFlag::query()->update(['enabled' => false]);
        $this->postJson(self::CREATE, $this->payload())->assertConflict();
        MarketplaceFeatureFlag::query()->update(['enabled' => true]);
        \App\Models\MarketplaceOffer::where('code', 'owner-plus')->update(['price_minor' => 100]);
        $this->postJson(self::CREATE, $this->payload())->assertUnprocessable();
        $this->assertDatabaseCount('marketplace_subscriptions', 0);
        $this->assertDatabaseCount('marzpay_sandbox_checkouts', 0);
        Http::assertNothingSent();
    }

    public function test_a_verified_sandbox_status_read_can_complete_the_documented_simulation(): void
    {
        $this->fakeProvider(['data' => ['transaction' => ['status' => 'sandbox']]]);
        $id = $this->postJson(self::CREATE, $this->payload())->assertCreated()->assertJsonPath('data.status', 'pending')->json('data.public_id');
        $this->verify($id)->assertOk()->assertJsonPath('data.status', 'paid');
    }

    public function test_a_callback_arriving_before_the_create_response_is_bound_without_double_activation(): void
    {
        Http::fake(function (Request $request) {
            $checkout = MarzPaySandboxCheckout::firstOrFail();
            if ($request->method() === 'POST') {
                $this->event()->assertOk();
            }

            return Http::response($this->providerData($checkout->merchant_reference, $request->method() === 'POST' ? 'sandbox' : 'completed'));
        });
        $this->postJson(self::CREATE, $this->payload())->assertCreated()->assertJsonPath('data.status', 'paid')
            ->assertJsonPath('data.request_state', 'submitted');
        $this->assertDatabaseCount('marketplace_payment_events', 1);
        $this->assertDatabaseCount('moderation_logs', 1);
    }

    public function test_foreign_organization_cannot_initiate_a_collection(): void
    {
        $this->fakeProvider();
        $org = \App\Models\PropertyOrganization::create(['legal_name' => 'Other Owners', 'representative_id' => User::factory()->create()->id]);
        $this->postJson(self::CREATE, $this->payload(['organization' => $org->public_id]))->assertForbidden();
        Http::assertNothingSent();
        $this->assertDatabaseCount('marketplace_payment_intents', 0);
    }

    public function test_pending_provider_requests_cannot_be_cancelled_or_replaced_until_reconciled(): void
    {
        $this->fakeProvider();
        $id = $this->postJson(self::CREATE, $this->payload())->assertCreated()->json('data.public_id');
        $subscription = MarketplaceSubscription::firstOrFail();
        $path = '/api/v1/marketplace/subscriptions/'.$subscription->public_id.'/cancel';
        $this->getJson('/api/v1/marketplace/subscriptions')->assertJsonPath('data.0.can_cancel', false)
            ->assertJsonMissingPath('data.0.awaiting_marzpay_confirmation');
        $this->postJson($path)->assertConflict();
        $this->postJson(self::CREATE, $this->payload(['idempotency_key' => (string) Str::uuid()]))->assertConflict();
        Http::assertSentCount(1);
        $this->verify($id)->assertOk()->assertJsonPath('data.status', 'paid');
        $this->getJson('/api/v1/marketplace/subscriptions')->assertJsonPath('data.0.can_cancel', true);
        $this->postJson($path)->assertOk();
        $this->assertSame(10, app(MarketplaceEntitlements::class)->listingLimit('UG', null, $this->owner->id));
    }

    public function test_lost_callback_can_be_recovered_by_independently_verifying_the_provider_uuid_without_resending(): void
    {
        $posts = 0;
        Http::fake(function (Request $request) use (&$posts) {
            if ($request->method() === 'POST') {
                $posts++;
                throw new ConnectionException('simulated timeout');
            }

            return Http::response($this->providerData(MarzPaySandboxCheckout::firstOrFail()->merchant_reference));
        });
        $this->postJson(self::CREATE, $this->payload())->assertStatus(503);
        $id = $this->postJson(self::CREATE, $this->payload())->assertOk()->json('data.public_id');
        $this->verify($id, ['transaction_uuid' => $this->transaction])->assertOk()
            ->assertJsonPath('data.status', 'paid')->assertJsonPath('data.transaction_uuid', $this->transaction);
        $this->assertSame(1, $posts);
    }

    public static function providerErrors(): array
    {
        return [[401], [429], [500]];
    }

    #[DataProvider('providerErrors')]
    public function test_uncertain_provider_errors_are_sanitized_and_not_resent(int $status): void
    {
        Http::fake([self::BASE => Http::response(['message' => 'private-provider-error'], $status)]);
        $response = $this->postJson(self::CREATE, $this->payload())->assertStatus(502);
        $this->assertStringNotContainsString('private-provider-error', $response->getContent());
        $this->postJson(self::CREATE, $this->payload())->assertOk()->assertJsonPath('data.request_state', 'unknown');
        Http::assertSentCount(1);
        $this->assertDatabaseHas('marketplace_subscriptions', ['status' => 'pending']);
    }

    public function test_callback_confirmation_survives_a_timeout_on_the_original_request(): void
    {
        Http::fake(function (Request $request) {
            if ($request->method() === 'POST') {
                $this->event()->assertOk();
                throw new ConnectionException('simulated timeout after callback');
            }

            return Http::response($this->providerData(MarzPaySandboxCheckout::firstOrFail()->merchant_reference));
        });
        $this->postJson(self::CREATE, $this->payload())->assertStatus(503);
        $this->postJson(self::CREATE, $this->payload())->assertOk()->assertJsonPath('data.status', 'paid')
            ->assertJsonPath('data.request_state', 'submitted');
        $this->assertDatabaseCount('moderation_logs', 1);
    }

    public static function failedStatuses(): array
    {
        return [['failed'], ['cancelled']];
    }

    #[DataProvider('failedStatuses')]
    public function test_known_failed_and_cancelled_outcomes_grant_no_entitlements(string $status): void
    {
        $this->key = (string) Str::uuid();
        $this->transaction = (string) Str::uuid();
        $this->fakeProvider(['data' => ['transaction' => ['status' => $status]]]);
        $id = $this->postJson(self::CREATE, $this->payload())->assertCreated()->json('data.public_id');
        $this->verify($id)->assertOk()->assertJsonPath('data.status', $status);
        $this->assertSame(3, app(MarketplaceEntitlements::class)->listingLimit('UG', null, $this->owner->id));
    }
}
