<?php

namespace App\Services;

use App\Contracts\MarketplacePaymentGateway;
use App\Contracts\VerifiedMarketplacePayment;
use App\Models\MarketplacePaymentIntent;

/** An outcome already read from a provider's API, reused without HTTP under database locks. */
final readonly class VerifiedOutcomeGateway implements MarketplacePaymentGateway
{
    public function __construct(private string $provider, private VerifiedMarketplacePayment $outcome) {}

    public function name(): string
    {
        return $this->provider;
    }

    public function verify(MarketplacePaymentIntent $intent, string $reference): VerifiedMarketplacePayment
    {
        return $this->outcome;
    }
}
