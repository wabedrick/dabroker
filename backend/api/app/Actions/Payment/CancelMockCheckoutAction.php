<?php

namespace App\Actions\Payment;

use App\Models\MarketplacePaymentIntent;
use App\Models\User;
use App\Services\SubscriptionBillingService;
use Illuminate\Support\Facades\DB;

/** Cancels a buyer's pending development checkout. Cancelling twice is allowed. */
final class CancelMockCheckoutAction
{
    public function __construct(private SubscriptionBillingService $billing) {}

    public function __invoke(User $buyer, MarketplacePaymentIntent $payment): void
    {
        $this->billing->assertSandbox();
        abort_unless((int) $payment->user_id === (int) $buyer->id && $payment->provider === 'mock', 403);
        DB::transaction(function () use ($payment): void {
            User::whereKey($payment->user_id)->lockForUpdate()->firstOrFail();
            $current = MarketplacePaymentIntent::whereKey($payment->id)->lockForUpdate()->firstOrFail();
            if ($current->status === 'cancelled') {
                return;
            }
            abort_unless($current->status === 'pending', 409, 'Only pending checkouts can be cancelled.');
            $current->update(['status' => 'cancelled']);
            $this->billing->applyVerifiedPayment($current);
        }, 3);
    }
}
