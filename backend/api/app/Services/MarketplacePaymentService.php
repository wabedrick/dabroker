<?php

namespace App\Services;

use App\Contracts\MarketplacePaymentGateway;
use App\Models\Booking;
use App\Models\MarketplacePaymentIntent;
use App\Models\User;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class MarketplacePaymentService
{
    public function prepareBooking(
        Booking $booking,
        User $customer,
        string $idempotencyKey,
        MarketplacePaymentGateway $gateway,
    ): MarketplacePaymentIntent {
        abort_unless((int) $booking->user_id === (int) $customer->id, 403);
        abort_unless(Str::isUuid($idempotencyKey), 422, 'Invalid idempotency key.');

        return DB::transaction(function () use ($booking, $customer, $idempotencyKey, $gateway) {
            User::whereKey($customer->id)->lockForUpdate()->firstOrFail();
            $current = Booking::whereKey($booking->id)->lockForUpdate()->firstOrFail();
            $existing = MarketplacePaymentIntent::where('user_id', $customer->id)
                ->where('idempotency_key', $idempotencyKey)->first();
            abort_if($existing && (int) $existing->booking_id !== (int) $booking->id, 409, 'Idempotency key already in use.');
            $existing ??= MarketplacePaymentIntent::where('booking_id', $booking->id)->first();
            if ($existing) {
                return $existing;
            }

            abort_unless($current->status === 'confirmed' && filled($current->price_currency), 409, 'Booking is not ready for payment.');
            $decimals = DB::table('marketplace_countries')->where('currency', $current->price_currency)
                ->where('active', true)->value('currency_decimals');
            abort_if($decimals === null, 409, 'The booking currency is not enabled for payment.');
            $scale = (int) $decimals;
            $minorAmount = bcmul($current->total_price, bcpow('10', (string) $scale), 0);
            abort_unless(bccomp($minorAmount, '0') === 1
                && bccomp(bcdiv($minorAmount, bcpow('10', (string) $scale), 4), $current->total_price, 4) === 0,
                409, 'The booking amount is incompatible with the currency.');

            return MarketplacePaymentIntent::create([
                'user_id' => $customer->id, 'booking_id' => $current->id, 'idempotency_key' => $idempotencyKey,
                'provider' => $gateway->name(), 'amount_minor' => (int) $minorAmount,
                'currency' => $current->price_currency, 'status' => 'pending',
            ]);
        }, 3);
    }

    public function reconcile(MarketplacePaymentIntent $intent, MarketplacePaymentGateway $gateway, string $reference): MarketplacePaymentIntent
    {
        abort_unless($intent->provider === $gateway->name(), 409, 'Incorrect payment provider.');
        $verified = $gateway->verify($intent, $reference);
        abort_unless($verified->merchantReference === $intent->public_id && $verified->providerReference === $reference
            && $verified->amountMinor === $intent->amount_minor && $verified->currency === $intent->currency, 409, 'Payment verification mismatch.');
        abort_unless(in_array($verified->status, ['pending', 'paid', 'failed', 'cancelled'], true), 409, 'Unknown payment status.');

        return DB::transaction(function () use ($intent, $verified): MarketplacePaymentIntent {
            User::whereKey($intent->user_id)->lockForUpdate()->firstOrFail();
            $current = MarketplacePaymentIntent::whereKey($intent->id)->lockForUpdate()->firstOrFail();
            abort_if($current->purpose !== 'booking' && in_array($current->status, ['failed', 'cancelled'], true) && $verified->status === 'paid',
                409, 'This development checkout is closed.');
            abort_if($current->provider_reference !== null && $current->provider_reference !== $verified->providerReference,
                409, 'Payment reference has already been established.');
            if (in_array($current->status, ['paid', 'partially_refunded', 'refunded'], true) || ($current->status !== 'pending' && $verified->status !== 'paid')) {
                return $current;
            }

            $current->update([
                'provider_reference' => $verified->providerReference, 'status' => $verified->status, 'verified_at' => now(),
            ]);
            app(SubscriptionBillingService::class)->applyVerifiedPayment($current);
            app(PromotionBillingService::class)->applyVerifiedPayment($current);
            $this->notifyPayer($current);
            $this->announceBookingPayment($current);

            return $current;
        }, 3);
    }

    /** Tells the host, or staff when the booking was cancelled before the money arrived. */
    private function announceBookingPayment(MarketplacePaymentIntent $payment): void
    {
        if ($payment->purpose !== 'booking' || $payment->status !== 'paid') {
            return;
        }
        $booking = Booking::with('lodging.host')->lockForUpdate()->findOrFail($payment->booking_id);
        if ($booking->status === 'cancelled') {
            $this->reportRefundReview($booking);

            return;
        }
        \App\Notifications\AccountNotification::send($booking->lodging?->host, new \App\Notifications\AccountNotification(
            'booking.paid', 'Booking paid',
            "The guest paid for their stay at {$booking->lodging?->title} from {$booking->check_in->toFormattedDateString()}.",
            \App\Notifications\AccountNotification::target('booking', $booking->public_id),
        ));
    }

    /** DaBroker does not refund automatically: staff decide, then refund in the provider's dashboard. */
    public function reportRefundReview(Booking $booking): void
    {
        $payment = MarketplacePaymentIntent::where('booking_id', $booking->id)->where('purpose', 'booking')->where('status', 'paid')->lockForUpdate()->first();
        if (! $payment) {
            return;
        }
        \App\Notifications\AccountNotification::staff(new \App\Notifications\AccountNotification(
            'payment.review', 'Refund to review',
            "Booking {$booking->public_id} is cancelled but was paid. Provider: {$payment->provider}, transaction {$payment->provider_reference}.",
        ));
        \App\Notifications\AccountNotification::send(User::find($booking->user_id), new \App\Notifications\AccountNotification(
            'payment.refund_review', 'Refund under review',
            'You paid for a booking that is now cancelled. Our team will review your refund and contact you.',
            \App\Notifications\AccountNotification::target('booking', $booking->public_id),
        ));
    }

    /** Tells the payer when a payment is confirmed or fails. */
    private function notifyPayer(MarketplacePaymentIntent $payment): void
    {
        $purpose = match ($payment->purpose) {
            'booking' => 'booking',
            'promotion' => 'listing promotion',
            default => 'subscription',
        };
        [$type, $title, $body] = match ($payment->status) {
            'paid' => ['payment.paid', 'Payment confirmed', "Your {$purpose} payment was confirmed."],
            'failed' => ['payment.failed', 'Payment failed', "Your {$purpose} payment did not go through. No charge was confirmed; you can try again."],
            default => [null, null, null],
        };
        if ($type !== null) {
            \App\Notifications\AccountNotification::send(User::find($payment->user_id), new \App\Notifications\AccountNotification(
                $type, $title, $body, \App\Notifications\AccountNotification::target('payment', $payment->public_id),
            ));
        }
    }
}
