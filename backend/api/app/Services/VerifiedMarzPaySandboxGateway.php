<?php

namespace App\Services;

use App\Contracts\MarketplacePaymentGateway;
use App\Contracts\VerifiedMarketplacePayment;
use App\Models\MarketplacePaymentIntent;

/** An outcome already read from MarzPay, reused without HTTP under database locks. */
final readonly class VerifiedMarzPaySandboxGateway implements MarketplacePaymentGateway
{
    public function __construct(private VerifiedMarketplacePayment $outcome) {}

    public function name(): string
    {
        return 'marzpay_sandbox';
    }

    public function verify(MarketplacePaymentIntent $intent, string $reference): VerifiedMarketplacePayment
    {
        app(MarzPaySandboxGateway::class)->assertConfigured();

        return $this->outcome;
    }
}
