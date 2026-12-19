<?php

namespace App\Actions\Payment;

use App\Models\MarketplacePaymentIntent;
use App\Models\MarzPaySandboxCheckout;
use App\Models\User;
use App\Services\MarzPaySandboxGateway;
use App\Services\SubscriptionBillingService;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

/**
 * Prices a Uganda subscription on the server, stores the checkout, then asks
 * MarzPay to collect. The phone number is kept only as a hash.
 */
final class PrepareMarzPayCheckoutAction
{
    public function __construct(
        private MarzPaySandboxGateway $gateway,
        private SubscriptionBillingService $billing,
    ) {}

    /**
     * @param  array{country: string, plan: string, interval: string, organization?: ?string, idempotency_key: string, phone_number: string}  $data
     * @return array{0: MarketplacePaymentIntent, 1: MarzPaySandboxCheckout}
     */
    public function __invoke(User $buyer, array $data): array
    {
        $phoneHash = MarzPaySandboxGateway::phoneHash($data['phone_number']);
        [$payment, $checkout] = DB::transaction(function () use ($buyer, $data, $phoneHash) {
            // The billing service locks the buyer until both records are committed.
            $payment = $this->billing->prepare($buyer, $data, 'marzpay_sandbox');
            abort_unless($payment->currency === 'UGX' && $payment->amount_minor >= 500 && $payment->amount_minor <= 10000000,
                422, 'Choose a Uganda plan priced between UGX 500 and UGX 10,000,000.');
            $checkout = MarzPaySandboxCheckout::firstOrCreate(['payment_id' => $payment->id], [
                'merchant_reference' => (string) Str::uuid(),
                'phone_hash' => $phoneHash,
            ]);
            abort_unless(hash_equals($checkout->phone_hash, $phoneHash), 409, 'This retry key belongs to a different payment number.');

            return [$payment, $checkout];
        }, 3);
        // Never hold database locks while waiting for a provider response.
        $this->gateway->initiate($payment, $checkout, $data['phone_number']);

        return [$payment, $checkout];
    }
}
