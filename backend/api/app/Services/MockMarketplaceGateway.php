<?php

namespace App\Services;

use App\Contracts\MarketplacePaymentGateway;
use App\Contracts\VerifiedMarketplacePayment;
use App\Models\MarketplacePaymentIntent;

/** Development-only signed provider outcome. Never registered as a live provider. */
class MockMarketplaceGateway implements MarketplacePaymentGateway
{
    public function __construct(private readonly VerifiedMarketplacePayment $outcome) {}
    public function name(): string { return 'mock'; }
    public function verify(MarketplacePaymentIntent $intent, string $reference): VerifiedMarketplacePayment
    {
        app(SubscriptionBillingService::class)->assertSandbox();
        return $this->outcome;
    }
}
