<?php

namespace App\Actions\Payment;

use App\Contracts\VerifiedMarketplacePayment;
use App\Models\MarketplacePaymentIntent;
use App\Models\MarzPaySandboxCheckout;
use App\Models\User;
use App\Services\MarketplacePaymentService;
use App\Services\VerifiedMarzPaySandboxGateway;
use Illuminate\Support\Facades\DB;

/**
 * Applies an outcome already read from MarzPay and binds the provider
 * transaction to the checkout. No HTTP call happens while locks are held.
 */
final class ReconcileMarzPayPaymentAction
{
    public function __construct(private MarketplacePaymentService $payments) {}

    public function __invoke(MarketplacePaymentIntent $payment, MarzPaySandboxCheckout $checkout,
        string $reference, VerifiedMarketplacePayment $outcome): MarketplacePaymentIntent
    {
        return DB::transaction(function () use ($payment, $checkout, $reference, $outcome) {
            User::whereKey($payment->user_id)->lockForUpdate()->firstOrFail();
            $current = MarzPaySandboxCheckout::whereKey($checkout->id)->lockForUpdate()->firstOrFail();
            abort_if($current->transaction_uuid !== null && $current->transaction_uuid !== $reference, 409, 'Sandbox transaction reference mismatch.');
            $verified = $this->payments->reconcile($payment, new VerifiedMarzPaySandboxGateway($outcome), $reference);
            $current->update(['transaction_uuid' => $reference, 'request_state' => 'submitted']);

            return $verified;
        }, 3);
    }
}
