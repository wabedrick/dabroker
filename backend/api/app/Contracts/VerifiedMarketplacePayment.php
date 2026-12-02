<?php

namespace App\Contracts;

final readonly class VerifiedMarketplacePayment
{
    public function __construct(
        public string $merchantReference,
        public string $providerReference,
        public string $currency,
        public int $amountMinor,
        public string $status,
    ) {}
}
