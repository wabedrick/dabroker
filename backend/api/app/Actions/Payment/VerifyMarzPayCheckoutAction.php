<?php

namespace App\Actions\Payment;

use App\Models\MarketplacePaymentIntent;
use App\Models\MarzPaySandboxCheckout;
use App\Services\MarzPaySandboxGateway;

/**
 * Reads a collection's status from MarzPay and applies it. The collection is
 * never resubmitted: without a known transaction there is nothing to check.
 */
final class VerifyMarzPayCheckoutAction
{
    public function __construct(
        private MarzPaySandboxGateway $gateway,
        private ReconcileMarzPayPaymentAction $reconcile,
    ) {}

    /** @return array{0: MarketplacePaymentIntent, 1: MarzPaySandboxCheckout} */
    public function __invoke(MarketplacePaymentIntent $payment, ?string $transactionUuid): array
    {
        $checkout = MarzPaySandboxCheckout::where('payment_id', $payment->id)->firstOrFail();
        $reference = $transactionUuid ?? $checkout->transaction_uuid;
        abort_unless($reference, 409, 'No provider transaction was confirmed. Await a signed callback or find the transaction UUID by merchant reference in MarzPay; do not resubmit the collection.');
        $outcome = $this->gateway->verify($payment, $reference);

        return [($this->reconcile)($payment, $checkout, $reference, $outcome), $checkout];
    }
}
