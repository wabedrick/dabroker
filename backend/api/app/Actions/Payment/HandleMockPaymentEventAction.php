<?php

namespace App\Actions\Payment;

use App\Contracts\VerifiedMarketplacePayment;
use App\Models\MarketplacePaymentIntent;
use App\Services\MarketplacePaymentService;
use App\Services\MockMarketplaceGateway;

/** Applies a signed event from the development payment provider. */
final class HandleMockPaymentEventAction
{
    public function __construct(
        private MarketplacePaymentService $payments,
        private ApplyPaymentEventOnceAction $applyOnce,
    ) {}

    /**
     * @param  array{event_id: string, payment: string, reference: string, currency: string, amount_minor: int|string, status: string}  $data
     * @param  string  $digest  SHA-256 of the raw request body
     */
    public function __invoke(array $data, string $digest): void
    {
        $intent = MarketplacePaymentIntent::where('public_id', $data['payment'])->where('provider', 'mock')->firstOrFail();
        ($this->applyOnce)($intent, 'mock', $data['event_id'], $digest, 'Conflicting webhook replay.', function () use ($intent, $data): void {
            $outcome = new VerifiedMarketplacePayment($intent->public_id, $data['reference'], $data['currency'], (int) $data['amount_minor'], $data['status']);
            $this->payments->reconcile($intent, new MockMarketplaceGateway($outcome), $data['reference']);
        });
    }
}
