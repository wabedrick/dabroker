<?php

namespace App\Contracts;

/** A transaction as Flutterwave's own API reported it. Amounts are in major units. */
final readonly class FlutterwaveTransaction
{
    public function __construct(
        public string $id,
        public string $txRef,
        public string $status,
        public string $amount,
        public string $currency,
    ) {}
}
