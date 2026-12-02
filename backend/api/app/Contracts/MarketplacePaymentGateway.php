<?php

namespace App\Contracts;

use App\Models\MarketplacePaymentIntent;

interface MarketplacePaymentGateway
{
    public function name(): string;

    /** The adapter must independently verify this result against the provider service. */
    public function verify(MarketplacePaymentIntent $intent, string $reference): VerifiedMarketplacePayment;
}
