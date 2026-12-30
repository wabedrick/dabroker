<?php

namespace App\Services;

use App\Contracts\FlutterwaveTransaction;
use App\Contracts\VerifiedMarketplacePayment;
use App\Enums\MarketplaceFeature;
use App\Models\Booking;
use App\Models\BookingSettlement;
use App\Models\FlutterwaveCheckout;
use App\Models\HostPayoutAccount;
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
        private readonly BookingSettlementService $settlements,
    ) {}

    /**
     * What the viewer may know and do about paying for this booking. The rules and
     * notes are complete sentences, so every client shows the same wording.
     *
     * @return array<string, mixed>
     */
    public function summary(Booking $booking, ?User $viewer): array
    {
        $booking->loadMissing(['payment', 'settlement', 'lodging']);
        $payment = $booking->payment;
        $paid = $payment && in_array($payment->status, self::PAID, true);
        $guest = (int) $booking->user_id === (int) $viewer?->id;
        $settlement = $paid ? $booking->settlement : null;
        $open = $this->settlements->arrivalWindowOpen($booking, $settlement) && $guest;

        return [
            'status' => $paid ? $payment->status : 'unpaid',
            'can_pay' => ! $paid && $guest && $this->payable($booking),
            'test' => $paid ? $payment->provider === FlutterwaveClient::TEST
                : $this->flutterwave->configured() && $this->flutterwave->provider() === FlutterwaveClient::TEST,
            'paid_at' => $paid ? $payment->verified_at?->toIso8601String() : null,
            // No deadline is shown for a payment that nobody can make.
            'due_at' => $paid || $booking->status !== 'confirmed' || ! $this->online($booking) ? null : $booking->payment_due_at?->toIso8601String(),
            'rules' => $guest && $booking->status === 'confirmed' && ($paid || $this->payable($booking)) ? BookingTerms::of($booking)->rules() : [],
            'cancel_note' => $settlement && $booking->status === 'confirmed' ? $this->cancelNote($booking, $settlement, $guest) : null,
            'message' => $settlement ? $this->message($booking, $settlement, $guest) : null,
            'can_confirm_arrival' => $open && $booking->arrived_at === null && $booking->status === 'confirmed',
            'can_report_problem' => $open && $settlement->problem_reported_at === null,
            'needs_payout_details' => ! $guest && $settlement !== null && in_array($settlement->payout_status, ['pending', 'held'], true)
                && ! HostPayoutAccount::where('user_id', $booking->lodging?->host_id)->exists(),
        ];
    }

    private function cancelNote(Booking $booking, BookingSettlement $settlement, bool $guest): string
    {
        if (! $guest) {
            return 'This booking is paid. If you cancel, the guest is refunded in full and you are not paid.';
        }
        $refund = $this->settlements->guestRefundNow($settlement, $booking);

        return $refund > 0 ? "If you cancel now, you will be refunded {$this->settlements->money($settlement, $refund)}."
            : 'If you cancel now, you will not be refunded.';
    }

    /** Where the money is, for the guest or the host. Neither is shown the other's amount. */
    private function message(Booking $booking, BookingSettlement $settlement, bool $guest): ?string
    {
        if ($guest) {
            $refund = $this->settlements->money($settlement, $settlement->refund_minor);

            return match (true) {
                $settlement->payout_status === 'held' => 'Our team is reviewing the problem you reported.',
                $settlement->refund_status === 'due' => "Your refund of {$refund} is being processed.",
                $settlement->refund_status === 'sent' => "Your refund of {$refund} was sent on ".BookingTerms::of($booking)->local($settlement->refund_sent_at).'.',
                $booking->status === 'cancelled' => 'No refund is due for this booking.',
                default => null,
            };
        }
        $payout = $this->settlements->money($settlement, $settlement->payout_minor);

        return match ($settlement->payout_status) {
            'held' => 'Your guest reported a problem. Your payout is on hold while our team reviews it.',
            'none' => 'No payout is due for this booking.',
            'sent' => "{$payout} was sent to you on ".BookingTerms::of($booking)->local($settlement->payout_sent_at).'.',
            default => $settlement->payout_due_at->isFuture()
                ? "You will be paid {$payout} after ".BookingTerms::of($booking)->local($settlement->payout_due_at).'.'
                : "Your payout of {$payout} is being processed.",
        };
    }

    /** Returns the address of a checkout page, or null when the booking turns out to be paid already. */
    public function checkout(Booking $booking, User $guest): ?string
    {
        abort_unless((int) $booking->user_id === (int) $guest->id, 403);
        if (in_array($booking->payment?->status, self::PAID, true)) {
            return null;
        }
        abort_unless($this->payable($booking), 409, 'This booking cannot be paid online right now.');
        if ($booking->payment_terms === null) {
            // Confirmed before these rules existed, so the ones shown now apply.
            $booking->update(['payment_terms' => BookingTerms::current($booking->lodging)]);
        }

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
        if (! $this->flutterwave->connected()) {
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

    /** Cancels confirmed bookings that were not paid in time. Returns how many were released. */
    public function releaseUnpaid(BookingStatusService $statuses): int
    {
        $released = 0;
        Booking::where('status', 'confirmed')->where('payment_due_at', '<=', now())
            ->whereNotIn('id', MarketplacePaymentIntent::whereIn('status', self::PAID)->whereNotNull('booking_id')->select('booking_id'))
            ->with(['payment', 'lodging'])->eachById(function (Booking $booking) use ($statuses, &$released): void {
                try {
                    // Nobody loses a booking they had no way to pay for, or may be paying for now.
                    if (! $this->online($booking) || ($booking->payment && ($this->check($booking->payment)->status !== 'pending'
                        || $this->checkouts($booking->payment)->where('expires_at', '>', now())->exists()))) {
                        return;
                    }
                    $released += $statuses->releaseUnpaid($booking) ? 1 : 0;
                } catch (\Throwable $error) {
                    report($error);
                }
            }, 50);

        return $released;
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
            BookingSettlement::where('payment_id', $payment->id)->update([
                'provider_fee_minor' => (int) bcadd(bcmul($transaction->fee, bcpow('10', (string) $scale), 4), '0.5', 0)]);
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
        return $booking->status === 'confirmed' && ! $booking->payment_due_at?->isPast() && $this->online($booking);
    }

    /** Whether this stay could be paid online at all, whatever its status. */
    public function online(Booking $booking): bool
    {
        if (! $this->flutterwave->configured() || blank($booking->price_currency)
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
