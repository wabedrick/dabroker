<?php

namespace App\Rules;

use Closure;
use Illuminate\Contracts\Validation\ValidationRule;

/** Caps how much a free-form array may store, measured as the JSON that is saved. */
class MaxJsonSize implements ValidationRule
{
    public function __construct(private readonly int $maxBytes = 16384) {}

    public function validate(string $attribute, mixed $value, Closure $fail): void
    {
        $json = json_encode($value);
        if ($json === false || strlen($json) > $this->maxBytes) {
            $fail('The :attribute field is too large.');
        }
    }
}
