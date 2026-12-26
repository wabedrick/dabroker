<?php

namespace App\Rules;

use Closure;
use Illuminate\Contracts\Validation\ValidationRule;
use Illuminate\Support\Carbon;

/** Caps how many days a date range covers, since every night is stored or returned. */
class MaxDateRange implements ValidationRule
{
    public function __construct(private readonly mixed $startDate, private readonly int $maxDays = 731) {}

    public function validate(string $attribute, mixed $value, Closure $fail): void
    {
        // The date rules report anything that is not a date.
        if (! is_string($this->startDate) || ! is_string($value) || ! strtotime($this->startDate) || ! strtotime($value)) {
            return;
        }
        if (Carbon::parse($this->startDate)->diffInDays(Carbon::parse($value)) > $this->maxDays) {
            $fail("Choose a date range of {$this->maxDays} days or fewer.");
        }
    }
}
