<?php

namespace App\Services;

use App\Contracts\FlutterwaveTransaction;
use App\Models\FlutterwaveCheckout;
use App\Models\MarketplacePaymentIntent;
use App\Models\User;
use Illuminate\Http\Client\ConnectionException;
use Illuminate\Http\Client\PendingRequest;
use Illuminate\Http\Client\Response;
use Illuminate\Support\Facades\Http;

/** Calls Flutterwave's v3 API. It reports what Flutterwave says and changes no payment. */
class FlutterwaveClient
{
    private const BASE = 'https://api.flutterwave.com/v3';

    public const LIVE = 'flutterwave';

    public const TEST = 'flutterwave_test';

    /** Test and live payments are recorded under different providers so they can never be confused. */
    public function provider(): string
    {
        return $this->isTest() ? self::TEST : self::LIVE;
    }

    /** Whether a new payment may start. */
    public function configured(): bool
    {
        return $this->connected() && ($this->isTest() || config('flutterwave.live_enabled'));
    }

    /**
     * Whether Flutterwave can be asked about payments that already started. This stays
     * true when live payments are switched off, so money already sent is still recorded.
     * A test key never works in production, where a test payment would look like a real one.
     */
    public function connected(): bool
    {
        return (str_starts_with($this->key(), 'FLWSECK-') || ($this->isTest() && ! app()->isProduction()))
            && filled(config('flutterwave.webhook_hash'));
    }

    /**
     * Opens a hosted checkout page and returns its address.
     *
     * @param  string  $amount  Major units, such as "50000" for UGX 50,000.
     */
    public function createLink(FlutterwaveCheckout $checkout, MarketplacePaymentIntent $payment, string $amount, User $payer, string $description): string
    {
        abort_unless($this->configured(), 503, 'Online payment is not available right now.');
        $response = $this->send(fn (PendingRequest $http) => $http->post(self::BASE.'/payments', [
            'tx_ref' => $checkout->tx_ref,
            'amount' => $amount,
            'currency' => $payment->currency,
            'redirect_url' => rtrim((string) config('app.url'), '/').'/payments/return',
            'customer' => ['email' => $payer->email, 'name' => $payer->name],
            'customizations' => ['title' => 'DaBroker', 'description' => $description],
            'configuration' => ['session_duration' => (int) config('flutterwave.session_minutes')],
        ]));
        $link = $response->json('data.link');
        $host = is_string($link) ? (string) parse_url($link, PHP_URL_HOST) : '';
        abort_unless($response->successful() && str_starts_with((string) $link, 'https://') && strlen($link) <= 500
            && ($host === 'flutterwave.com' || str_ends_with($host, '.flutterwave.com')),
            502, 'The payment page could not be opened. You have not been charged. Please try again.');

        return $link;
    }

    public function findById(string $id): ?FlutterwaveTransaction
    {
        return ctype_digit($id)
            ? $this->transaction($this->send(fn (PendingRequest $http) => $http->get(self::BASE."/transactions/{$id}/verify")))
            : null;
    }

    public function findByReference(string $txRef): ?FlutterwaveTransaction
    {
        return $this->transaction($this->send(
            fn (PendingRequest $http) => $http->get(self::BASE.'/transactions/verify_by_reference', ['tx_ref' => $txRef])));
    }

    /** Null means Flutterwave has no such transaction, which is normal until somebody pays. */
    private function transaction(Response $response): ?FlutterwaveTransaction
    {
        if (in_array($response->status(), [400, 404], true)) {
            return null;
        }
        abort_unless($response->successful(), 502, 'The payment could not be checked right now. Please try again shortly.');
        $data = $response->json('data');
        if (! is_array($data)) {
            return null;
        }
        $amount = $data['amount'] ?? null;
        abort_unless((is_int($data['id'] ?? null) || ctype_digit((string) ($data['id'] ?? '')))
            && is_string($data['tx_ref'] ?? null) && is_string($data['status'] ?? null)
            && is_string($data['currency'] ?? null) && is_numeric($amount),
            502, 'The payment could not be checked right now. Please try again shortly.');

        $charged = $data['charged_amount'] ?? $amount;
        $fee = is_numeric($data['app_fee'] ?? null) && is_numeric($charged) && (float) $charged <= (float) $amount
            ? max(0.0, (float) $data['app_fee']) : 0.0;

        return new FlutterwaveTransaction((string) $data['id'], $data['tx_ref'], $data['status'],
            number_format((float) $amount, 4, '.', ''), $data['currency'], number_format($fee, 4, '.', ''));
    }

    /** @param  callable(PendingRequest): Response  $request */
    private function send(callable $request): Response
    {
        abort_unless($this->connected(), 503, 'Online payment is not available right now.');
        try {
            return $request(Http::withToken($this->key())->acceptJson()->asJson()
                ->connectTimeout(5)->timeout(15)->withoutRedirecting());
        } catch (ConnectionException) {
            abort(503, 'The payment service did not respond. Please try again shortly.');
        }
    }

    private function isTest(): bool
    {
        return str_starts_with($this->key(), 'FLWSECK_TEST-');
    }

    private function key(): string
    {
        return trim((string) config('flutterwave.secret_key'));
    }
}
