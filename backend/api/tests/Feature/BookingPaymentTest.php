<?php

namespace Tests\Feature;

use App\Models\Booking;
use App\Models\FlutterwaveCheckout;
use App\Models\Lodging;
use App\Models\MarketplaceFeatureFlag;
use App\Models\MarketplacePaymentIntent;
use App\Models\User;
use Database\Seeders\UgandaMarketplaceSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\Factory;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\Http;
use Illuminate\Testing\TestResponse;
use PHPUnit\Framework\Attributes\DataProvider;
use Spatie\Permission\Models\Role;
use Tests\TestCase;

class BookingPaymentTest extends TestCase
{
    use RefreshDatabase;

    private const LINK = 'https://checkout.flutterwave.com/v3/hosted/pay/flwlnk-1';

    private User $guest;

    private User $host;

    private User $admin;

    private Booking $booking;

    /** What Flutterwave's API says about each reference it knows. @var array<string, array<string, mixed>> */
    private array $transactions = [];

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(UgandaMarketplaceSeeder::class);
        config(['flutterwave.secret_key' => 'FLWSECK_TEST-abc', 'flutterwave.webhook_hash' => 'dashboard-hash',
            'flutterwave.live_enabled' => false, 'app.url' => 'https://api.example.test']);
        MarketplaceFeatureFlag::create(['scope' => 'UG', 'feature' => 'accommodation_payments', 'enabled' => true]);
        $this->guest = User::factory()->create();
        $this->host = User::factory()->create();
        Role::findOrCreate('admin', 'web');
        $this->admin = User::factory()->create(['status' => 'active']);
        $this->admin->assignRole('admin');
        $this->booking = Booking::factory()->create([
            'user_id' => $this->guest->id, 'status' => 'confirmed', 'price_currency' => 'UGX', 'total_price' => '150000.00',
            'lodging_id' => Lodging::factory()->create(['host_id' => $this->host->id, 'country' => 'Uganda'])->id,
            'check_in' => today()->addDays(10), 'check_out' => today()->addDays(12),
        ]);
        Http::preventStrayRequests();
        Http::fake(function (Request $request) {
            if ($request->method() === 'POST') {
                return Http::response(['status' => 'success', 'data' => ['link' => self::LINK]]);
            }
            foreach ($this->transactions as $reference => $transaction) {
                if (str_contains($request->url(), "tx_ref={$reference}") || str_contains($request->url(), "/transactions/{$transaction['id']}/verify")) {
                    return Http::response(['status' => 'success', 'data' => $transaction]);
                }
            }

            return Http::response(['status' => 'error', 'message' => 'No transaction was found for this id', 'data' => null], 400);
        });
    }

    private function pay(?User $as = null): TestResponse
    {
        return $this->actingAs($as ?? $this->guest, 'sanctum')->postJson("/api/v1/bookings/{$this->booking->public_id}/payment");
    }

    private function check(?User $as = null): TestResponse
    {
        return $this->actingAs($as ?? $this->guest, 'sanctum')->postJson("/api/v1/bookings/{$this->booking->public_id}/payment/verify");
    }

    /** Makes Flutterwave report a transaction for the newest payment page. */
    private function transaction(array $changes = []): array
    {
        $reference = FlutterwaveCheckout::latest('id')->firstOrFail()->tx_ref;

        return $this->transactions[$reference] = ['id' => 9001, 'tx_ref' => $reference, 'status' => 'successful',
            'amount' => 150000, 'currency' => 'UGX', ...$changes];
    }

    private function webhook(array $transaction, ?string $hash = 'dashboard-hash', string $event = 'charge.completed'): TestResponse
    {
        return $this->postJson('/api/v1/marketplace/webhooks/flutterwave', ['event' => $event, 'data' => $transaction],
            $hash === null ? [] : ['verif-hash' => $hash]);
    }

    private function paymentStatus(): string
    {
        return MarketplacePaymentIntent::where('booking_id', $this->booking->id)->value('status') ?? 'none';
    }

    private function notified(User $user, string $type): int
    {
        return $user->notifications()->get()->where('data.type', $type)->count();
    }

    public function test_a_guest_opens_a_page_priced_by_the_server_and_becomes_paid_only_after_flutterwave_confirms(): void
    {
        $this->pay()->assertOk()->assertJsonPath('data.checkout_url', self::LINK)
            ->assertJsonPath('data.status', 'unpaid')->assertJsonPath('data.test', true);
        Http::assertSent(fn (Request $request) => $request->url() === 'https://api.flutterwave.com/v3/payments'
            && $request->hasHeader('Authorization', 'Bearer FLWSECK_TEST-abc')
            && $request['amount'] === '150000' && $request['currency'] === 'UGX'
            && $request['customer']['email'] === $this->guest->email
            && $request['redirect_url'] === 'https://api.example.test/payments/return');

        $this->check()->assertOk()->assertJsonPath('data.status', 'unpaid');
        $this->transaction();
        $this->check()->assertOk()->assertJsonPath('data.status', 'paid')->assertJsonPath('data.can_pay', false);
        $this->assertSame(1, $this->notified($this->guest, 'payment.paid'));
        $this->assertSame(1, $this->notified($this->host, 'booking.paid'));

        // Both people see it, and paying again opens nothing.
        foreach ([$this->guest, $this->host] as $person) {
            $this->actingAs($person, 'sanctum')->getJson("/api/v1/bookings/{$this->booking->public_id}")
                ->assertJsonPath('data.payment.status', 'paid');
        }
        $this->pay()->assertOk()->assertJsonPath('data.checkout_url', null)->assertJsonPath('data.status', 'paid');
        $this->assertSame(1, FlutterwaveCheckout::count());
        $this->getJson('/api/v1/marketplace/payments')->assertJsonPath('data.0.provider', 'flutterwave_test');
    }

    public function test_a_webhook_confirms_the_payment_once_however_often_it_repeats(): void
    {
        $this->pay();
        $transaction = $this->transaction();
        $this->webhook($transaction)->assertOk();
        $this->webhook($transaction)->assertOk();
        $this->assertSame('paid', $this->paymentStatus());
        $this->assertSame(1, $this->notified($this->host, 'booking.paid'));
        $this->assertSame(0, $this->notified($this->admin, 'payment.review'));
    }

    public function test_a_webhook_is_refused_without_the_secret_and_its_contents_are_never_believed(): void
    {
        $this->pay();
        $reference = FlutterwaveCheckout::sole()->tx_ref;
        $claim = ['id' => 9001, 'tx_ref' => $reference, 'status' => 'successful', 'amount' => 150000, 'currency' => 'UGX'];
        $this->webhook($claim, null)->assertUnauthorized();
        $this->webhook($claim, 'guess')->assertUnauthorized();
        // Correct secret, but Flutterwave knows no such payment.
        $this->webhook($claim)->assertOk();
        $this->assertSame('pending', $this->paymentStatus());
        // A real transaction that belongs to something else.
        $this->transactions['other'] = [...$claim, 'tx_ref' => 'other'];
        $this->webhook($claim)->assertOk();
        $this->assertSame('pending', $this->paymentStatus());
        // Events and references that are not ours are acknowledged and ignored.
        $this->webhook(['id' => 1, 'tx_ref' => 'someone-else'])->assertOk();
        $this->webhook(['id' => ['x'], 'tx_ref' => ['y']])->assertOk();
        $this->webhook($claim, event: 'transfer.completed')->assertOk();
        $this->assertSame('pending', $this->paymentStatus());

        config(['flutterwave.webhook_hash' => null]);
        $this->webhook($claim, '')->assertStatus(503);
    }

    #[DataProvider('wrongMoney')]
    public function test_the_wrong_money_never_pays_a_booking_and_staff_are_told_once(array $changes): void
    {
        $this->pay();
        $transaction = $this->transaction($changes);
        $this->webhook($transaction)->assertOk();
        $this->check()->assertJsonPath('data.status', 'unpaid');
        $this->assertSame('pending', $this->paymentStatus());
        $this->assertSame(1, $this->notified($this->admin, 'payment.review'));
    }

    public static function wrongMoney(): array
    {
        return ['too little' => [['amount' => 1500]], 'a fraction short' => [['amount' => 149999.99]], 'other currency' => [['currency' => 'KES']]];
    }

    public function test_a_failed_attempt_can_be_followed_by_a_successful_one(): void
    {
        $this->pay();
        $this->webhook($this->transaction(['status' => 'failed']))->assertOk();
        $this->assertSame('pending', $this->paymentStatus());
        $this->webhook($this->transaction(['id' => 9002]))->assertOk();
        $this->assertSame('paid', $this->paymentStatus());
    }

    public function test_an_open_page_is_reused_and_an_expired_one_is_checked_before_a_new_one_opens(): void
    {
        $this->pay();
        $this->pay()->assertJsonPath('data.checkout_url', self::LINK);
        $this->assertSame(1, FlutterwaveCheckout::count());

        $this->travel(31)->minutes();
        $this->pay()->assertJsonPath('data.checkout_url', self::LINK);
        $this->assertSame(2, FlutterwaveCheckout::count());

        // The second page was paid, but nobody told us.
        $this->transaction();
        $this->travel(31)->minutes();
        $this->pay()->assertOk()->assertJsonPath('data.checkout_url', null)->assertJsonPath('data.status', 'paid');
        $this->assertSame(2, FlutterwaveCheckout::count());
    }

    public function test_paying_two_pages_alerts_staff_to_refund_one(): void
    {
        $this->pay();
        $first = $this->transaction();
        unset($this->transactions[$first['tx_ref']]);
        $this->travel(31)->minutes();
        $this->pay();
        $this->webhook($this->transaction(['id' => 9002]))->assertOk();
        $this->transactions[$first['tx_ref']] = $first;
        $this->webhook($first)->assertOk();
        $this->webhook($first)->assertOk();
        $this->assertSame('9002', MarketplacePaymentIntent::sole()->provider_reference);
        $this->assertSame(1, $this->notified($this->admin, 'payment.review'));
    }

    public function test_the_scheduled_check_finds_a_payment_whose_webhook_was_lost(): void
    {
        $this->pay();
        $this->transaction();
        $this->artisan('bookings:check-payments')->expectsOutput('1 bookings became paid.')->assertSuccessful();
        $this->assertSame('paid', $this->paymentStatus());
    }

    public function test_only_the_guest_can_pay_or_check(): void
    {
        foreach ([$this->host, User::factory()->create()] as $other) {
            $this->pay($other)->assertForbidden();
            $this->check($other)->assertForbidden();
        }
        $this->actingAs($this->host, 'sanctum')->getJson("/api/v1/bookings/{$this->booking->public_id}")
            ->assertJsonPath('data.payment.can_pay', false);
        $this->assertSame(0, FlutterwaveCheckout::count());
    }

    #[DataProvider('unpayable')]
    public function test_a_booking_that_cannot_be_paid_offers_no_payment(array $booking, array $config = [], bool $flag = true): void
    {
        $this->booking->update($booking);
        config($config);
        MarketplaceFeatureFlag::query()->update(['enabled' => $flag]);
        $this->pay()->assertStatus(409);
        $this->getJson("/api/v1/bookings/{$this->booking->public_id}")->assertOk()->assertJsonPath('data.payment.can_pay', false);
        Http::assertNothingSent();
    }

    public static function unpayable(): array
    {
        return [
            'not confirmed yet' => [['status' => 'pending']],
            'cancelled' => [['status' => 'cancelled']],
            'stay is over' => [['check_in' => '2026-01-01', 'check_out' => '2026-01-02']],
            'currency not supported' => [['price_currency' => 'USD']],
            'no recorded currency' => [['price_currency' => null]],
            'free' => [['total_price' => '0.00']],
            'switched off' => [[], [], false],
            'no key' => [[], ['flutterwave.secret_key' => null]],
            'live key without permission' => [[], ['flutterwave.secret_key' => 'FLWSECK-live']],
            'webhook not protected' => [[], ['flutterwave.webhook_hash' => null]],
        ];
    }

    public function test_a_live_key_works_once_allowed_and_is_recorded_separately(): void
    {
        $this->pay();
        config(['flutterwave.secret_key' => 'FLWSECK-live', 'flutterwave.live_enabled' => true]);
        $this->pay()->assertOk()->assertJsonPath('data.test', false);
        $this->assertSame('flutterwave', MarketplacePaymentIntent::sole()->provider);
        // The test page was not reused for a live payment.
        $this->assertSame(2, FlutterwaveCheckout::count());
    }

    public function test_switching_live_payments_off_stops_new_payments_but_records_money_already_sent(): void
    {
        config(['flutterwave.secret_key' => 'FLWSECK-live', 'flutterwave.live_enabled' => true]);
        $this->booking->update(['payment_due_at' => now()->addHours(5)]);
        $this->pay()->assertOk()->assertJsonPath('data.checkout_url', self::LINK);
        config(['flutterwave.live_enabled' => false]);

        $this->getJson("/api/v1/bookings/{$this->booking->public_id}")->assertJsonPath('data.payment.can_pay', false)
            ->assertJsonPath('data.payment.due_at', null)->assertJsonPath('data.payment.rules', []);
        $this->pay()->assertStatus(409);
        $this->assertSame(1, FlutterwaveCheckout::count());
        // The guest cannot lose a booking they are no longer able to pay for.
        $this->booking->update(['payment_due_at' => now()->subHour()]);
        $this->artisan('bookings:settle')->assertSuccessful();
        $this->assertSame('confirmed', $this->booking->fresh()->status);

        $this->check()->assertOk()->assertJsonPath('data.status', 'unpaid');
        $this->webhook($this->transaction())->assertOk();
        $this->assertSame('paid', $this->paymentStatus());
        $this->getJson("/api/v1/bookings/{$this->booking->public_id}")->assertJsonPath('data.payment.status', 'paid');
    }

    public function test_a_test_key_does_nothing_in_production(): void
    {
        $this->pay()->assertOk();
        $this->app->detectEnvironment(fn (): string => 'production');
        config(['flutterwave.live_enabled' => true]);
        $this->getJson('/api/v1/features')->assertOk()->assertJsonPath('data.online_payments', false);
        $this->pay()->assertStatus(409);
        $this->getJson("/api/v1/bookings/{$this->booking->public_id}")->assertJsonPath('data.payment.can_pay', false)->assertJsonPath('data.payment.test', false);
        // Somebody finishing a test payment cannot make a real booking look paid.
        $transaction = $this->transaction();
        $this->webhook($transaction);
        $this->check();
        $this->artisan('bookings:check-payments')->expectsOutput('0 bookings became paid.');
        $this->assertSame('pending', $this->paymentStatus());
    }

    public function test_a_client_cannot_mark_a_booking_as_paid(): void
    {
        $this->actingAs($this->guest, 'sanctum')->putJson("/api/v1/bookings/{$this->booking->public_id}", ['status' => 'paid', 'payment_status' => 'paid']);
        $this->postJson("/api/v1/bookings/{$this->booking->public_id}/payment/verify", ['status' => 'paid', 'paid_at' => now()->toIso8601String()])
            ->assertOk()->assertJsonPath('data.status', 'unpaid');
        $this->get('/payments/return?status=successful&transaction_id=1');
        $this->assertSame('none', $this->paymentStatus());
        $this->assertDatabaseMissing('booking_settlements', ['booking_id' => $this->booking->id]);
    }

    public function test_cancelling_a_paid_booking_asks_staff_to_review_the_refund(): void
    {
        $this->pay();
        $this->webhook($this->transaction());
        $this->actingAs($this->guest, 'sanctum')->putJson("/api/v1/bookings/{$this->booking->public_id}", ['status' => 'cancelled', 'reason' => 'Change of plans'])->assertOk();
        $this->assertSame(1, $this->notified($this->admin, 'payment.review'));
        $this->assertSame(1, $this->notified($this->guest, 'payment.refund_review'));
        $this->getJson("/api/v1/bookings/{$this->booking->public_id}")->assertJsonPath('data.payment.status', 'paid');
    }

    public function test_money_arriving_after_a_cancellation_is_recorded_and_reviewed(): void
    {
        $this->pay();
        $this->booking->update(['status' => 'cancelled']);
        $this->webhook($this->transaction())->assertOk();
        $this->assertSame('paid', $this->paymentStatus());
        $this->assertSame(1, $this->notified($this->admin, 'payment.review'));
        $this->assertSame(0, $this->notified($this->host, 'booking.paid'));
    }

    public function test_cancelling_an_unpaid_booking_mentions_no_refund(): void
    {
        $this->pay();
        $this->actingAs($this->guest, 'sanctum')->putJson("/api/v1/bookings/{$this->booking->public_id}", ['status' => 'cancelled', 'reason' => 'Change of plans'])->assertOk();
        $this->assertSame(0, $this->notified($this->guest, 'payment.refund_review'));
    }

    #[DataProvider('badProviderAnswers')]
    public function test_a_bad_answer_opens_nothing_and_can_be_retried(mixed $answer, int $status): void
    {
        Http::swap(new Factory);
        Http::fake(fn () => $answer instanceof \Closure ? $answer() : Http::response(...$answer));
        $this->pay()->assertStatus($status);
        $this->assertSame(0, FlutterwaveCheckout::whereNotNull('link')->count());
        Http::swap(new Factory);
        Http::fake(fn () => Http::response(['data' => ['link' => self::LINK]]));
        $this->pay()->assertOk()->assertJsonPath('data.checkout_url', self::LINK);
    }

    public static function badProviderAnswers(): array
    {
        return [
            'refused' => [[['status' => 'error', 'message' => 'Invalid key FLWSECK'], 401], 502],
            'another site' => [[['data' => ['link' => 'https://flutterwave.com.evil.test/pay']]], 502],
            'not secure' => [[['data' => ['link' => 'http://checkout.flutterwave.com/pay']]], 502],
            'no answer' => [fn () => throw new ConnectionException('timeout'), 503],
        ];
    }

    public function test_the_return_page_says_nothing_about_the_outcome(): void
    {
        $this->get('/payments/return?status=successful&tx_ref=%3Cscript%3E&transaction_id=1')->assertOk()
            ->assertSee('brokerapp://open/bookings', false)->assertDontSee('successful')->assertDontSee('script');
        $this->assertSame('none', $this->paymentStatus());
    }

    public function test_booking_lists_do_not_load_payments(): void
    {
        $this->actingAs($this->guest, 'sanctum')->getJson('/api/v1/bookings')->assertOk()->assertJsonMissingPath('data.0.payment');
    }
}
