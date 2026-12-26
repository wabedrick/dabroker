<?php

namespace App\Services;

use App\Contracts\FlutterwaveTransaction;
use App\Contracts\VerifiedMarketplacePayment;
use App\Enums\MarketplaceFeature;
use App\Models\Booking;
use App\Models\FlutterwaveCheckout;
use App\Models\MarketplacePaymentIntent;
use App\Models\User;
use App\Notifications\AccountNotification;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

/**
 * Lets a guest pay for a confirmed booking through Flutterwave.
 *
 * A booking becomes paid only when Flutterwave's API reports a successful
 * transaction for the exact amount and currency. The app, the return page and
 * the webhook can each prompt that check, but none of them is believed.
 */
class BookingPaymentService
{
    public const PAID = ['paid', 'partially_refunded', 'refunded'];

    /** Pages are checked for this long after they open, in case a webhook is missed. */
    private const FOLLOW_UP_HOURS = 48;

    public function __construct(
        private readonly FlutterwaveClient $flutterwave,
        private readonly MarketplacePaymentService $payments,
        private readonly MarketplaceRollout $rollout,
    ) {}

    /** @return array{status: string, can_pay: bool, test: bool, paid_at: ?string} */
    public function summary(Booking $booking, ?User $viewer): array
    {
        $payment = $booking->payment;
        $paid = $payment && in_array($payment->status, self::PAID, true);

        return [
            'status' => $paid ? $payment->status : 'unpaid',
            'can_pay' => ! $paid && (int) $booking->user_id === (int) $viewer?->id && $this->payable($booking),
            'test' => $paid ? $payment->provider === FlutterwaveClient::TEST : $this->flutterwave->provider() === FlutterwaveClient::TEST,
            'paid_at' => $paid ? $payment->verified_at?->toIso8601String() : null,
        ];
    }

    /** Returns the address of a checkout page, or null when the booking turns out to be paid already. */
    public function checkout(Booking $booking, User $guest): ?string
    {
        abort_unless((int) $booking->user_id === (int) $guest->id, 403);
        if (in_array($booking->payment?->status, self::PAID, true)) {
            return null;
        }
        abort_unless($this->payable($booking), 409, 'This booking cannot be paid online right now.');

        // Two taps must not open two pages that could both be paid.
        $lock = Cache::lock('booking-checkout:'.$booking->id, 60);
        abort_unless($lock->get(), 409, 'Your payment page is already opening. Please wait a moment.');
        try {
            $payment = $this->payments->prepareBooking($booking, $guest, (string) Str::uuid(),
                new VerifiedOutcomeGateway($this->flutterwave->provider(), new VerifiedMarketplacePayment('', '', '', 0, 'pending')));
            // An earlier page may have been paid without us hearing about it.
            if ($this->check($payment)->status !== 'pending') {
                return null;
            }
            $open = $this->checkouts($payment)->whereNotNull('link')->where('expires_at', '>', now()->addMinutes(2))->latest('id')->first();
            if ($open && $payment->provider === $this->flutterwave->provider()) {
                return $open->link;
            }
            if ($payment->provider !== $this->flutterwave->provider()) {
                // Still unpaid, so it can move from test to live mode.
                $payment->update(['provider' => $this->flutterwave->provider()]);
            }
            $checkout = FlutterwaveCheckout::create(['payment_id' => $payment->id, 'tx_ref' => (string) Str::uuid()]);
            $scale = $this->decimals($payment->currency);
            $link = $this->flutterwave->createLink($checkout, $payment, bcdiv((string) $payment->amount_minor, bcpow('10', (string) $scale), $scale),
                $guest, 'Booking at '.Str::limit((string) $booking->lodging->title, 80));
            $checkout->update(['link' => $link, 'expires_at' => now()->addMinutes((int) config('flutterwave.session_minutes'))]);

            return $link;
        } finally {
            $lock->release();
        }
    }

    /** Asks Flutterwave about every page opened for this payment that is not known to be paid. */
    public function check(MarketplacePaymentIntent $payment): MarketplacePaymentIntent
    {
        if ($payment->provider === $this->flutterwave->provider()) {
            foreach ($this->checkouts($payment)->with('payment')->whereNull('paid_at')->whereNotNull('link')
                ->where('created_at', '>', now()->subHours(self::FOLLOW_UP_HOURS))->latest('id')->limit(5)->get() as $checkout) {
                if ($transaction = $this->flutterwave->findByReference($checkout->tx_ref)) {
                    $this->settle($checkout, $transaction);
                }
            }
        }

        return $payment->refresh();
    }

    /** Handles a webhook. Its contents only say which transaction to look up. */
    public function handleCallback(string $txRef, string $transactionId): void
    {
        $checkout = FlutterwaveCheckout::where('tx_ref', $txRef)->first();
        // The Flutterwave account may also take payments that are not ours.
        if ($checkout && $checkout->payment->provider === $this->flutterwave->provider()
            && $transaction = $this->flutterwave->findById($transactionId)) {
            $this->settle($checkout, $transaction);
        }
    }

    /** Finds payments whose webhook never arrived. Returns how many became paid. */
    public function reconcileOpenCheckouts(): int
    {
        if (! $this->flutterwave->configured()) {
            return 0;
        }
        $paid = 0;
        MarketplacePaymentIntent::where('provider', $this->flutterwave->provider())->where('status', 'pending')
            ->whereIn('id', FlutterwaveCheckout::whereNull('paid_at')->whereNotNull('link')
                ->where('created_at', '>', now()->subHours(self::FOLLOW_UP_HOURS))->select('payment_id'))
            ->eachById(function (MarketplacePaymentIntent $payment) use (&$paid): void {
                try {
                    $paid += $this->check($payment)->status === 'paid' ? 1 : 0;
                } catch (\Throwable $error) {
                    // One unreachable payment must not stop the others.
                    report($error);
                }
            }, 50);

        return $paid;
    }

    private function settle(FlutterwaveCheckout $checkout, FlutterwaveTransaction $transaction): void
    {
        if ($transaction->txRef !== $checkout->tx_ref || $transaction->status !== 'successful') {
            // A failed attempt leaves the page open, so the guest can try again.
            return;
        }
        ['user_id' => $guestId, 'booking_id' => $bookingId] = $checkout->payment->only(['user_id', 'booking_id']);
        DB::transaction(function () use ($checkout, $transaction, $guestId, $bookingId): void {
            User::whereKey($guestId)->lockForUpdate()->firstOrFail();
            // Same order as a cancellation, so whichever comes second sees the other.
            Booking::whereKey($bookingId)->lockForUpdate()->firstOrFail();
            $payment = MarketplacePaymentIntent::whereKey($checkout->payment_id)->lockForUpdate()->firstOrFail();
            $scale = $this->decimals($payment->currency);
            $expected = bcdiv((string) $payment->amount_minor, bcpow('10', (string) $scale), $scale);
            if ($transaction->currency !== $payment->currency || bccomp($transaction->amount, $expected, 4) !== 0) {
                $this->alertOnce($payment, $transaction, 'Payment needs review',
                    "Flutterwave transaction {$transaction->id} was for {$transaction->currency} {$transaction->amount}, but the booking costs {$payment->currency} {$expected}. The booking was not marked as paid.");

                return;
            }
            if (in_array($payment->status, self::PAID, true)) {
                if ($payment->provider_reference !== $transaction->id) {
                    $this->alertOnce($payment, $transaction, 'Booking paid twice',
                        "Flutterwave transaction {$transaction->id} paid again for a booking that transaction {$payment->provider_reference} had already paid. Refund one of them in Flutterwave.");
                }

                return;
            }
            $this->payments->reconcile($payment, new VerifiedOutcomeGateway($payment->provider,
                new VerifiedMarketplacePayment($payment->public_id, $transaction->id, $payment->currency, $payment->amount_minor, 'paid')), $transaction->id);
            $checkout->update(['paid_at' => now()]);
        }, 3);
    }

    /** Webhooks repeat, so staff hear about each problem transaction once. */
    private function alertOnce(MarketplacePaymentIntent $payment, FlutterwaveTransaction $transaction, string $title, string $body): void
    {
        $new = DB::table('marketplace_payment_events')->insertOrIgnore([
            'payment_id' => $payment->id, 'provider' => $payment->provider, 'event_id' => 'review:'.$transaction->id,
            'payload_hash' => hash('sha256', $body), 'created_at' => now(), 'updated_at' => now(),
        ]);
        if ($new) {
            $booking = Booking::whereKey($payment->booking_id)->value('public_id');
            AccountNotification::staff(new AccountNotification('payment.review', $title, "{$body} Booking {$booking}."));
        }
    }

    private function payable(Booking $booking): bool
    {
        if (! $this->flutterwave->configured() || $booking->status !== 'confirmed' || blank($booking->price_currency)
            || bccomp((string) $booking->total_price, '0', 2) !== 1 || $booking->check_out->lt(today())) {
            return false;
        }
        $country = DB::table('marketplace_countries')->where('active', true)->where('currency', $booking->price_currency)
            ->where(fn ($query) => $query->where('code', strtoupper((string) $booking->lodging?->country))->orWhere('name', $booking->lodging?->country))
            ->value('code');

        return $country !== null && $this->rollout->enabled(MarketplaceFeature::AccommodationPayments, $country);
    }

    private function decimals(string $currency): int
    {
        return (int) DB::table('marketplace_countries')->where('currency', $currency)->value('currency_decimals');
    }

    private function checkouts(MarketplacePaymentIntent $payment): Builder
    {
        return FlutterwaveCheckout::where('payment_id', $payment->id);
    }
}
