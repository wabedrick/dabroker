<?php

namespace App\Actions\Payment;

use App\Models\MarketplacePaymentIntent;
use App\Models\MarzPaySandboxCheckout;
use App\Services\MarzPaySandboxGateway;

/**
 * Applies a signed MarzPay callback. The signature alone grants nothing:
 * MarzPay is queried independently and must report the same outcome.
 */
final class HandleMarzPayCallbackAction
{
    public function __construct(
        private MarzPaySandboxGateway $gateway,
        private ReconcileMarzPayPaymentAction $reconcile,
        private ApplyPaymentEventOnceAction $applyOnce,
    ) {}

    /** @param  array{event_type: string, transaction: array{uuid: string, reference: string, status: string, amount: array{raw: int|string}}}  $data */
    public function __invoke(array $data): void
    {
        abort_unless($data['event_type'] === 'collection.'.$data['transaction']['status'], 409, 'Conflicting sandbox event status.');
        $checkout = MarzPaySandboxCheckout::where('merchant_reference', $data['transaction']['reference'])->firstOrFail();
        $payment = MarketplacePaymentIntent::findOrFail($checkout->payment_id);
        abort_unless($payment->provider === $this->gateway->name() && $payment->amount_minor === (int) $data['transaction']['amount']['raw'],
            409, 'Sandbox event amount mismatch.');
        $reference = $data['transaction']['uuid'];
        $digest = hash('sha256', json_encode([$checkout->merchant_reference, $reference, $data['event_type'], $payment->amount_minor, 'UGX', 'sandbox']));
        // Query MarzPay outside the transaction. Reconciliation rechecks local state under the buyer lock.
        $outcome = $this->gateway->verify($payment, $reference);
        $expected = match ($data['transaction']['status']) {
            'completed' => 'paid', 'failed' => 'failed', 'cancelled' => 'cancelled',
        };
        abort_unless($outcome->status === $expected, 409, 'MarzPay has not confirmed this sandbox event.');
        ($this->applyOnce)($payment, $this->gateway->name(), $reference.':'.$data['event_type'], $digest,
            'Conflicting sandbox callback replay.',
            fn () => ($this->reconcile)($payment, $checkout, $reference, $outcome));
    }
}
