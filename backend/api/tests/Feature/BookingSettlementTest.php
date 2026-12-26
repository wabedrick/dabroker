<?php

namespace Tests\Feature;

use App\Models\Booking;
use App\Models\BookingSettlement;
use App\Models\FlutterwaveCheckout;
use App\Models\HostPayoutAccount;
use App\Models\Lodging;
use App\Models\MarketplaceFeatureFlag;
use App\Models\MarketplacePaymentIntent;
use App\Models\ModerationLog;
use App\Models\User;
use Carbon\CarbonImmutable;
use Database\Seeders\UgandaMarketplaceSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\Factory;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Testing\TestResponse;
use PHPUnit\Framework\Attributes\DataProvider;
use Spatie\Permission\Models\Permission;
use Spatie\Permission\Models\Role;
use Tests\TestCase;

/** Check-in is 20 January 2027 at 14:00 in Kampala, which is 11:00 UTC. */
class BookingSettlementTest extends TestCase
{
    use RefreshDatabase;

    private User $guest;

    private User $host;

    private User $admin;

    private Lodging $lodging;

    private Booking $booking;

    private ?array $transaction = null;

    protected function setUp(): void
    {
        parent::setUp();
        $this->travelTo(CarbonImmutable::parse('2027-01-01 08:00', 'UTC'));
        $this->seed(UgandaMarketplaceSeeder::class);
        config(['flutterwave.secret_key' => 'FLWSECK_TEST-abc', 'flutterwave.webhook_hash' => 'dashboard-hash', 'flutterwave.live_enabled' => false]);
        MarketplaceFeatureFlag::create(['scope' => 'UG', 'feature' => 'accommodation_payments', 'enabled' => true]);
        $this->guest = User::factory()->create();
        $this->host = User::factory()->create();
        Permission::findOrCreate('marketplace.manage_billing', 'web');
        Role::findOrCreate('admin', 'web')->givePermissionTo('marketplace.manage_billing');
        $this->admin = $this->staff();
        $this->lodging = Lodging::factory()->create(['host_id' => $this->host->id, 'country' => 'Uganda', 'total_rooms' => 5]);
        $this->booking = $this->newBooking();
        $this->fakeFlutterwave();
    }

    private function staff(): User
    {
        return tap(User::factory()->create(['status' => 'active']))->assignRole('admin');
    }

    private function newBooking(array $changes = []): Booking
    {
        return Booking::factory()->create(['user_id' => $this->guest->id, 'lodging_id' => $this->lodging->id, 'status' => 'pending',
            'price_currency' => 'UGX', 'total_price' => '100000.00', 'commission_basis_points' => 1000, 'commission_amount' => '10000.00',
            'rooms_count' => 1, 'check_in' => '2027-01-20', 'check_out' => '2027-01-22', ...$changes]);
    }

    private function fakeFlutterwave(): void
    {
        Http::swap(new Factory);
        Http::fake(fn (Request $request) => match (true) {
            $request->method() === 'POST' => Http::response(['data' => ['link' => 'https://checkout.flutterwave.com/pay']]),
            $this->transaction !== null => Http::response(['data' => $this->transaction]),
            default => Http::response(['data' => null], 404),
        });
    }

    private function confirm(?Booking $booking = null): void
    {
        $this->as($this->host)->postJson('/api/v1/host/bookings/'.($booking ?? $this->booking)->public_id.'/approve')->assertOk();
    }

    private function as(User $user): static
    {
        return $this->actingAs($user, 'sanctum');
    }

    private function path(string $action = ''): string
    {
        return "/api/v1/bookings/{$this->booking->public_id}{$action}";
    }

    private function openPage(): TestResponse
    {
        return $this->as($this->guest)->postJson($this->path('/payment'));
    }

    private function pay(array $changes = []): BookingSettlement
    {
        $this->openPage()->assertOk();
        $this->transaction = ['id' => 9001, 'tx_ref' => FlutterwaveCheckout::latest('id')->firstOrFail()->tx_ref, 'status' => 'successful',
            'amount' => 100000, 'charged_amount' => 100000, 'app_fee' => 2900, 'currency' => 'UGX', ...$changes];
        $this->postJson($this->path('/payment/verify'))->assertOk()->assertJsonPath('data.status', 'paid');

        return BookingSettlement::sole();
    }

    private function confirmAndPay(): BookingSettlement
    {
        $this->confirm();

        return $this->pay();
    }

    private function cancel(User $by): TestResponse
    {
        return $this->as($by)->putJson($this->path(), ['status' => 'cancelled', 'reason' => 'Plans changed']);
    }

    private function payment(User $as): array
    {
        return $this->as($as)->getJson($this->path())->assertOk()->json('data.payment');
    }

    private function decide(string $action, array $data, ?User $as = null): TestResponse
    {
        return $this->as($as ?? $this->admin)->postJson('/api/v1/admin/marketplace/settlements/'.BookingSettlement::sole()->public_id."/{$action}", $data);
    }

    private function notified(User $user, string $type): int
    {
        return $user->notifications()->get()->where('data.type', $type)->count();
    }

    private function assertShares(int $refund, int $withheld, int $payout, int $commission): void
    {
        $settlement = BookingSettlement::sole();
        $this->assertSame([$refund, $withheld, $payout, $commission],
            [$settlement->refund_minor, $settlement->withheld_fee_minor, $settlement->payout_minor, $settlement->commission_minor]);
        $this->assertSame($settlement->paid_minor, $refund + $withheld + $payout + $commission);
    }

    private function account(): HostPayoutAccount
    {
        return HostPayoutAccount::create(['user_id' => $this->host->id, 'method' => 'mobile_money', 'provider' => 'MTN', 'account_name' => 'Host', 'account_number' => '256700001234']);
    }

    public function test_a_confirmed_booking_shows_its_deadline_and_rules_before_payment(): void
    {
        $this->confirm();
        $payment = $this->payment($this->guest);
        $this->assertTrue($payment['can_pay']);
        $this->assertSame('2027-01-02T08:00:00+00:00', $payment['due_at']);
        $this->assertStringContainsString('15 Jan 2027, 14:00 for a full refund, less the payment fee', $payment['rules'][0]);
        $this->assertStringContainsString('19 Jan 2027, 14:00 for a 50% refund', $payment['rules'][1]);
        $this->assertStringContainsString('no refund', $payment['rules'][2]);
        $this->assertSame([], $this->payment($this->host)['rules']);
        $this->assertStringContainsString('Pay by 2 Jan 2027, 11:00', $this->guest->notifications()->get()->pluck('data.body')->implode(' '));
    }

    #[DataProvider('guestCancellations')]
    public function test_a_guest_who_cancels_is_refunded_by_the_time_left(string $at, int $refund, int $withheld, int $payout, int $commission): void
    {
        $this->confirmAndPay();
        $this->travelTo(CarbonImmutable::parse($at, 'UTC'));
        $this->assertStringContainsString($refund ? 'UGX '.number_format($refund) : 'not be refunded', $this->payment($this->guest)['cancel_note']);
        $this->cancel($this->guest)->assertOk();
        $this->assertShares($refund, $withheld, $payout, $commission);
        $settlement = BookingSettlement::sole();
        $this->assertSame($refund ? 'due' : 'none', $settlement->refund_status);
        $this->assertSame($payout ? 'pending' : 'none', $settlement->payout_status);
        $this->assertSame($refund ? 1 : 0, $this->notified($this->admin, 'payment.review'));
        // The host still waits for the original check-in.
        $this->assertSame('2027-01-21 11:00:00', $settlement->payout_due_at->toDateTimeString());
    }

    public static function guestCancellations(): array
    {
        return [
            'five days before' => ['2027-01-15 11:00:00', 97100, 2900, 0, 0],
            'just under five days' => ['2027-01-15 11:00:01', 47100, 2900, 45000, 5000],
            'a day before' => ['2027-01-19 11:00:00', 47100, 2900, 45000, 5000],
            'just under a day' => ['2027-01-19 11:00:01', 0, 0, 90000, 10000],
            'after check-in' => ['2027-01-20 15:00:00', 0, 0, 90000, 10000],
        ];
    }

    public function test_a_fee_the_guest_paid_on_top_is_not_withheld_again(): void
    {
        $this->confirm();
        $this->pay(['charged_amount' => 102900]);
        $this->cancel($this->guest)->assertOk();
        $this->assertShares(100000, 0, 0, 0);
    }

    public function test_a_host_who_cancels_is_not_paid_and_the_guest_gets_everything_back(): void
    {
        $this->confirmAndPay();
        $this->travelTo(CarbonImmutable::parse('2027-01-20 09:00', 'UTC'));
        $this->cancel($this->host)->assertOk();
        $this->assertShares(100000, 0, 0, 0);
        $this->assertSame('none', BookingSettlement::sole()->payout_status);
        $this->assertSame(0, $this->notified($this->admin, 'booking.host_cancellations'));

        $second = $this->newBooking();
        $this->confirm($second);
        $this->as($this->host)->putJson("/api/v1/bookings/{$second->public_id}", ['status' => 'cancelled', 'reason' => 'No'])->assertOk();
        $this->assertSame(1, $this->notified($this->admin, 'booking.host_cancellations'));
    }

    public function test_later_rule_changes_do_not_affect_a_confirmed_booking(): void
    {
        $this->confirm();
        config(['bookings.terms.full_refund_hours' => 2400, 'bookings.terms.partial_refund_percent' => 10]);
        $this->pay();
        $this->cancel($this->guest)->assertOk();
        $this->assertShares(97100, 2900, 0, 0);
    }

    public function test_the_lodging_check_in_time_sets_the_deadlines_and_is_fixed_at_confirmation(): void
    {
        $lodging = "/api/v1/host/lodgings/{$this->lodging->public_id}";
        $this->as($this->guest)->getJson($this->path())->assertJsonPath('data.check_in_time', '14:00');
        foreach (['25:00', '9am', '', null] as $bad) {
            $this->as($this->host)->putJson($lodging, ['check_in_time' => $bad])->assertUnprocessable();
        }
        $this->putJson($lodging, ['check_in_time' => '18:30'])->assertOk()->assertJsonPath('data.check_in_time', '18:30');
        $this->as($this->guest)->getJson($this->path())->assertJsonPath('data.check_in_time', '18:30');
        $this->confirm();
        $this->putJson($lodging, ['check_in_time' => '09:00'])->assertOk();

        $booking = $this->as($this->guest)->getJson($this->path())->assertJsonPath('data.check_in_time', '18:30');
        $this->assertStringContainsString('15 Jan 2027, 18:30', $booking->json('data.payment.rules.0'));
        // 18:30 in Kampala is 15:30 UTC, and the host is due a day later.
        $this->assertSame('2027-01-21 15:30:00', $this->pay()->payout_due_at->toDateTimeString());
        $this->travelTo(CarbonImmutable::parse('2027-01-15 15:30', 'UTC'));
        $this->cancel($this->guest)->assertOk();
        $this->assertShares(97100, 2900, 0, 0);
    }

    public function test_an_unpaid_booking_is_released_only_after_its_deadline(): void
    {
        $this->confirm();
        $this->travel(23)->hours();
        $this->artisan('bookings:settle')->assertSuccessful();
        $this->assertSame('confirmed', $this->booking->refresh()->status);

        // The page opened before the deadline may still be paid.
        $this->travel(50)->minutes();
        $this->openPage()->assertOk();
        $this->travel(15)->minutes();
        $this->openPage()->assertStatus(409);
        $this->artisan('bookings:settle');
        $this->assertSame('confirmed', $this->booking->refresh()->status);

        $this->travel(20)->minutes();
        $this->artisan('bookings:settle')->expectsOutputToContain('Released 1');
        $this->assertSame(['cancelled', 'system'], [$this->booking->refresh()->status, $this->booking->cancelled_by]);
        $this->assertSame(1, $this->notified($this->guest, 'booking.unpaid'));
        $this->assertSame(1, $this->notified($this->host, 'booking.unpaid'));

        // Money that arrives even later goes back in full.
        $this->transaction = ['id' => 9001, 'tx_ref' => FlutterwaveCheckout::sole()->tx_ref, 'status' => 'successful', 'amount' => 100000, 'app_fee' => 2900, 'currency' => 'UGX'];
        $this->artisan('bookings:check-payments');
        $this->assertShares(100000, 0, 0, 0);
    }

    public function test_a_payment_we_had_not_heard_about_saves_the_booking(): void
    {
        $this->confirm();
        $this->openPage();
        $this->transaction = ['id' => 9001, 'tx_ref' => FlutterwaveCheckout::sole()->tx_ref, 'status' => 'successful', 'amount' => 100000, 'currency' => 'UGX'];
        $this->travel(25)->hours();
        $this->artisan('bookings:settle');
        $this->assertSame('confirmed', $this->booking->refresh()->status);
        $this->assertSame('paid', MarketplacePaymentIntent::sole()->status);
    }

    public function test_nobody_loses_a_booking_they_could_not_pay_for(): void
    {
        $this->confirm();
        $this->openPage();
        $this->travel(25)->hours();
        Http::swap(new Factory);
        Http::fake(fn () => throw new ConnectionException('down'));
        $this->artisan('bookings:settle')->assertSuccessful();
        $this->assertSame('confirmed', $this->booking->refresh()->status);

        $this->fakeFlutterwave();
        MarketplaceFeatureFlag::query()->update(['enabled' => false]);
        $this->artisan('bookings:settle');
        $this->assertSame('confirmed', $this->booking->refresh()->status);

        // Confirmed while online payment is off: payment stays optional.
        $other = $this->newBooking();
        $this->confirm($other);
        $this->assertNull($other->refresh()->payment_due_at);
    }

    public function test_the_guest_confirms_arrival_and_the_host_is_paid_a_day_later(): void
    {
        $this->confirmAndPay();
        $this->account();
        $this->as($this->guest)->postJson($this->path('/arrival'))->assertStatus(409);
        $this->travelTo(CarbonImmutable::parse('2027-01-20 14:30', 'UTC'));
        $this->as($this->host)->postJson($this->path('/arrival'))->assertForbidden();
        $this->assertTrue($this->payment($this->guest)['can_confirm_arrival']);
        $this->as($this->guest)->postJson($this->path('/arrival'))->assertOk()->assertJsonPath('data.can_confirm_arrival', false);
        $this->assertStringContainsString('UGX 90,000 after 21 Jan 2027, 17:30', $this->payment($this->host)['message']);
        $this->assertNull($this->payment($this->guest)['message']);

        $this->decide('payout', ['amount_minor' => 90000, 'reference' => 'TRF-1'])->assertStatus(409);
        $this->artisan('bookings:settle')->expectsOutputToContain('0 payouts');
        $this->travel(25)->hours();
        $this->artisan('bookings:settle')->expectsOutputToContain('1 payouts');
        $this->artisan('bookings:settle')->expectsOutputToContain('0 payouts');
        $this->assertSame(1, $this->notified($this->admin, 'payment.payout_due'));
        $this->as($this->guest)->postJson($this->path('/problem'), ['problem' => 'The room was not clean'])->assertStatus(409);

        $this->decide('payout', ['amount_minor' => 100000, 'reference' => 'TRF-1'])->assertStatus(409);
        $this->decide('payout', ['amount_minor' => 90000, 'reference' => 'TRF-1'])->assertOk()->assertJsonPath('data.payout_status', 'sent');
        $this->decide('payout', ['amount_minor' => 90000, 'reference' => 'TRF-1'])->assertOk();
        $this->decide('payout', ['amount_minor' => 90000, 'reference' => 'TRF-2'])->assertStatus(409);
        $this->assertSame(1, $this->notified($this->host, 'payment.payout_sent'));
        $this->assertStringNotContainsString('256700001234', ModerationLog::where('action', 'booking_payout_recorded')->sole()->toJson());
        $this->cancel($this->host)->assertStatus(409);
        $this->assertSame('confirmed', $this->booking->refresh()->status);
    }

    public function test_a_no_show_pays_the_host_without_anyone_doing_anything(): void
    {
        $this->confirmAndPay();
        $this->travelTo(CarbonImmutable::parse('2027-01-21 11:00:01', 'UTC'));
        $this->artisan('bookings:settle')->expectsOutputToContain('1 payouts');
        $this->assertShares(0, 0, 90000, 10000);
        // Staff cannot pay a host who has not said where.
        $this->assertSame(1, $this->notified($this->host, 'payment.payout_details'));
        $this->decide('payout', ['amount_minor' => 90000, 'reference' => 'TRF-1'])->assertStatus(409);
        $this->assertTrue($this->payment($this->host)['needs_payout_details']);
    }

    public function test_a_reported_problem_holds_the_payout_until_staff_decide(): void
    {
        $this->confirmAndPay();
        $this->account();
        $this->travelTo(CarbonImmutable::parse('2027-01-20 12:00', 'UTC'));
        $report = fn (User $as) => $this->as($as)->postJson($this->path('/problem'), ['problem' => 'The room does not exist']);
        $report($this->host)->assertForbidden();
        $report($this->guest)->assertOk()->assertJsonPath('data.can_report_problem', false);
        $report($this->guest)->assertStatus(409);
        $this->assertSame(1, $this->notified($this->admin, 'payment.review'));
        $this->cancel($this->guest)->assertStatus(409);

        $this->travel(3)->days();
        $this->artisan('bookings:settle')->expectsOutputToContain('0 payouts');
        $this->decide('payout', ['amount_minor' => 90000, 'reference' => 'TRF-1'])->assertStatus(409);
        $this->decide('resolve', ['refund_percent' => 101, 'note' => 'x'])->assertUnprocessable();
        $this->decide('resolve', ['refund_percent' => 40, 'note' => 'Room was smaller than listed.'])->assertOk();
        $this->assertShares(40000, 0, 54000, 6000);
        $this->decide('resolve', ['refund_percent' => 100, 'note' => 'Again'])->assertStatus(409);
        // A later cancellation cannot undo the decision.
        $this->cancel($this->guest)->assertStatus(409);
        $this->decide('refund', ['amount_minor' => 40000, 'reference' => 'RF-1'])->assertOk();
        $this->decide('payout', ['amount_minor' => 54000, 'reference' => 'TRF-1'])->assertOk();
        $this->assertSame('partially_refunded', MarketplacePaymentIntent::sole()->status);
    }

    public function test_a_recorded_refund_updates_the_payment_once(): void
    {
        $this->confirmAndPay();
        $this->cancel($this->host);
        $this->assertStringContainsString('UGX 100,000 is being processed', $this->payment($this->guest)['message']);
        $this->decide('refund', ['amount_minor' => 5, 'reference' => 'RF-1'])->assertStatus(409);
        $this->decide('refund', ['amount_minor' => 100000, 'reference' => 'RF-1'])->assertOk();
        $this->decide('refund', ['amount_minor' => 100000, 'reference' => 'RF-1'])->assertOk();
        $this->assertSame(1, DB::table('marketplace_refunds')->count());
        $this->assertSame(['refunded', 100000], [MarketplacePaymentIntent::sole()->status, MarketplacePaymentIntent::sole()->refunded_minor]);
        $this->assertSame('refunded', $this->payment($this->guest)['status']);
        $this->assertStringContainsString('was sent on', $this->payment($this->guest)['message']);
    }

    public function test_only_uninvolved_billing_staff_can_see_or_settle_payments(): void
    {
        $this->confirmAndPay();
        $this->account();
        $this->travelTo(CarbonImmutable::parse('2027-01-22', 'UTC'));
        $list = '/api/v1/admin/marketplace/settlements';
        $body = ['amount_minor' => 90000, 'reference' => 'TRF-1'];
        foreach ([$this->guest, $this->host] as $person) {
            $this->as($person)->getJson($list)->assertForbidden();
            $this->decide('payout', $body, $person)->assertForbidden();
        }
        $this->host->assignRole('admin');
        $this->decide('payout', $body, $this->host->fresh())->assertForbidden();
        $this->as($this->admin)->getJson($list)->assertOk()->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.payout_due', true)->assertJsonPath('data.0.new_host', true)->assertJsonPath('data.0.test', true)
            ->assertJsonPath('data.0.account.number', '256700001234');
        $this->getJson("{$list}?view=done")->assertJsonCount(0, 'data');
        $this->lodging->delete();
        $this->getJson($list)->assertOk()->assertJsonCount(1, 'data');
        $this->decide('payout', $body)->assertOk();
        $this->getJson("{$list}?view=done")->assertJsonCount(1, 'data');
    }

    public function test_a_host_cannot_complete_a_paid_stay_early_to_block_a_refund(): void
    {
        $this->confirmAndPay();
        $complete = fn () => $this->as($this->host)->putJson($this->path(), ['status' => 'completed']);
        $complete()->assertStatus(409);
        $this->travelTo(CarbonImmutable::parse('2027-01-20 12:00', 'UTC'));
        $complete()->assertOk();
        // The guest can still report a problem in time.
        $this->as($this->guest)->postJson($this->path('/problem'), ['problem' => 'The host sent us away'])->assertOk();
    }

    public function test_payout_details_are_encrypted_masked_and_only_for_hosts(): void
    {
        $url = '/api/v1/marketplace/payout-account';
        $data = ['method' => 'mobile_money', 'provider' => 'MTN', 'account_name' => 'Host Name', 'account_number' => '+256 700 001-234'];
        $this->as($this->guest)->putJson($url, $data)->assertForbidden();
        $this->as($this->host)->getJson($url)->assertOk()->assertJsonPath('data', null);
        $this->putJson($url, [...$data, 'account_number' => '12ab'])->assertUnprocessable();
        $this->putJson($url, $data)->assertOk()->assertJsonPath('data.account_number', '•••• 1234');
        $this->putJson($url, [...$data, 'method' => 'bank', 'provider' => 'Stanbic', 'account_number' => '9030001112223'])->assertOk();
        $this->assertSame(1, HostPayoutAccount::count());
        $this->assertStringNotContainsString('9030001112223', json_encode(DB::table('host_payout_accounts')->get()));
        $this->assertSame(2, $this->notified($this->host, 'payment.payout_details'));
        $this->as($this->guest)->getJson($url)->assertJsonPath('data', null);
    }
}
