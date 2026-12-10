<?php

namespace App\Services;

use App\Contracts\MarketplacePaymentGateway;
use App\Contracts\VerifiedMarketplacePayment;
use App\Models\MarketplacePaymentIntent;
use App\Models\MarzPaySandboxCheckout;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\PendingRequest;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;

class MarzPaySandboxGateway implements MarketplacePaymentGateway
{
    private const BASE = 'https://wallet.wearemarz.com/api/v1';

    public function name(): string
    {
        return 'marzpay_sandbox';
    }

    public function assertConfigured(): void
    {
        abort_unless(app()->environment('local', 'testing') && config('marketplace.sandbox_billing')
            && config('marzpay.sandbox_enabled') && config('marzpay.sandbox_account_confirmed'),
            409, 'MarzPay sandbox testing is disabled. No live checkout is available.');
        abort_unless(filled(config('marzpay.api_key')) && filled(config('marzpay.api_secret'))
            && filled(config('marzpay.webhook_secret')) && filter_var(config('marzpay.callback_url'), FILTER_VALIDATE_URL)
            && parse_url(config('marzpay.callback_url'), PHP_URL_SCHEME) === 'https',
            503, 'MarzPay sandbox credentials and HTTPS callback must be configured.');
    }

    public static function phoneHash(string $phone): string
    {
        return hash_hmac('sha256', $phone, (string) config('app.key'));
    }

    private function client(): PendingRequest
    {
        $this->assertConfigured();

        return Http::withBasicAuth(config('marzpay.api_key'), config('marzpay.api_secret'))
            ->acceptJson()->asJson()->connectTimeout(5)->timeout(15)->withoutRedirecting();
    }

    public function initiate(MarketplacePaymentIntent $payment, MarzPaySandboxCheckout $checkout, string $phone): void
    {
        $this->assertConfigured();
        abort_unless($payment->provider === $this->name() && $payment->purpose === 'subscription'
            && $payment->currency === 'UGX' && ($payment->snapshot['request']['country'] ?? null) === 'UG'
            && $payment->amount_minor >= 500 && $payment->amount_minor <= 10000000, 422, 'This sandbox collection requires a Uganda plan priced between UGX 500 and UGX 10,000,000.');
        if ($payment->fresh()->status !== 'pending') {
            return;
        }
        // A committed atomic claim precedes HTTP. Never resend after a timeout/crash:
        // duplicate-reference errors are not a guarantee the first collection failed.
        if (! MarzPaySandboxCheckout::whereKey($checkout->id)->where('request_state', 'prepared')->update(['request_state' => 'submitting'])) {
            return;
        }
        try {
            $response = $this->client()->post(self::BASE.'/collect-money', [
                'amount' => $payment->amount_minor, 'country' => 'UG', 'currency' => 'UGX',
                'method' => 'mobile_money', 'phone_number' => $phone,
                'reference' => $checkout->merchant_reference,
                'description' => 'DaBroker owner subscription sandbox test',
                'callback_url' => config('marzpay.callback_url'),
            ]);
        } catch (ConnectionException $error) {
            $this->markUnknown($checkout);
            abort(503, 'MarzPay did not confirm the request. Do not create another checkout; reconcile this test first.');
        }
        if (! $response->successful()) {
            $this->markUnknown($checkout);
            abort(502, 'MarzPay did not accept or confirm the request. Reconcile this sandbox checkout before retrying.');
        }
        $data = $response->json('data');
        $uuid = is_array($data) ? ($data['transaction']['uuid'] ?? null) : null;
        if (! is_string($uuid) || ! Str::isUuid($uuid)
            || ($data['transaction']['reference'] ?? null) !== $checkout->merchant_reference
            || ($data['collection']['mode'] ?? null) !== 'sandbox'
            || ! $this->matchesAmount($data['collection']['amount']['raw'] ?? null, $payment->amount_minor)
            || ($data['collection']['amount']['currency'] ?? null) !== 'UGX') {
            $this->markUnknown($checkout);
            abort(502, 'MarzPay did not return the expected sandbox transaction. No account access was granted.');
        }
        // The callback may arrive first; never replace an independently bound UUID.
        $bound = MarzPaySandboxCheckout::whereKey($checkout->id)
            ->where(fn ($q) => $q->whereNull('transaction_uuid')->orWhere('transaction_uuid', $uuid))
            ->update(['transaction_uuid' => $uuid, 'request_state' => 'submitted']);
        abort_unless($bound, 409, 'The sandbox transaction reference conflicts with the verified callback.');
        // Even a synchronous "sandbox" status is not payment verification.
    }

    public function verify(MarketplacePaymentIntent $intent, string $reference): VerifiedMarketplacePayment
    {
        $this->assertConfigured();
        abort_unless($intent->provider === $this->name() && Str::isUuid($reference), 409, 'Incorrect sandbox transaction.');
        $checkout = MarzPaySandboxCheckout::where('payment_id', $intent->id)->firstOrFail();
        abort_if($checkout->transaction_uuid !== null && $checkout->transaction_uuid !== $reference, 409, 'Sandbox transaction reference mismatch.');
        try {
            $response = $this->client()->get(self::BASE.'/collect-money/'.$reference);
        } catch (ConnectionException $error) {
            abort(503, 'MarzPay status is temporarily unavailable. No account access was changed.');
        }
        abort_unless($response->successful(), 502, 'MarzPay could not verify this sandbox transaction.');
        $data = $response->json('data');
        abort_unless(is_array($data) && ($data['collection']['mode'] ?? null) === 'sandbox'
            && ($data['transaction']['uuid'] ?? null) === $reference
            && ($data['transaction']['reference'] ?? null) === $checkout->merchant_reference,
            409, 'Sandbox transaction verification mismatch.');
        $amount = $data['transaction']['amount'] ?? $data['collection']['amount'] ?? [];
        $raw = $amount['raw'] ?? null;
        // UGX has no decimal minor units. Never compare the fee or net amount.
        abort_unless($this->matchesAmount($raw, $intent->amount_minor) && ($amount['currency'] ?? null) === $intent->currency,
            409, 'Sandbox transaction amount mismatch.');
        if (isset($data['collection']['amount'])) {
            abort_unless($this->matchesAmount($data['collection']['amount']['raw'] ?? null, $intent->amount_minor)
                && ($data['collection']['amount']['currency'] ?? null) === $intent->currency, 409, 'Sandbox collection amount mismatch.');
        }
        $status = match ($data['transaction']['status'] ?? null) {
            'pending', 'processing' => 'pending',
            // A provider status read can confirm MarzPay's documented completed
            // sandbox simulation; the initiation response alone never grants access.
            'sandbox' => 'paid',
            'completed' => 'paid', 'failed' => 'failed', 'cancelled' => 'cancelled',
            default => abort(409, 'Unknown MarzPay sandbox status.'),
        };

        return new VerifiedMarketplacePayment($intent->public_id, $reference, $intent->currency, (int) $raw, $status);
    }

    private function markUnknown(MarzPaySandboxCheckout $checkout): void
    {
        // A callback may have verified and bound the transaction before HTTP returns.
        MarzPaySandboxCheckout::whereKey($checkout->id)->where('request_state', 'submitting')
            ->update(['request_state' => 'unknown']);
    }

    private function matchesAmount(mixed $raw, int $expected): bool
    {
        return (is_int($raw) || is_string($raw) || is_float($raw))
            && preg_match('/^[0-9]+(?:\.0+)?$/D', (string) $raw) && (float) $raw === (float) $expected;
    }
}
