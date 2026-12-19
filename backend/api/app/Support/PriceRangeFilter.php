<?php

namespace App\Support;

use Illuminate\Contracts\Database\Query\Builder;

/**
 * Filters listings priced in UGX or USD by a range given in one currency.
 *
 * The range is converted with the configured USD to UGX rate, so a listing
 * matches whichever currency it is priced in. Any currency other than UGX
 * (including a malformed value) is treated as USD.
 */
final class PriceRangeFilter
{
    public static function apply(Builder $query, string $column, ?float $min, ?float $max, mixed $currency): void
    {
        $rate = config('app.exchange_rate_usd_ugx', 3800);
        [$own, $other] = $currency === 'UGX' ? ['UGX', 'USD'] : ['USD', 'UGX'];
        $convert = fn (?float $amount) => $amount === null ? null : ($own === 'UGX' ? $amount / $rate : $amount * $rate);

        $query->where(fn ($prices) => $prices
            ->where(fn ($q) => self::range($q->where('currency', $own), $column, $min, $max))
            ->orWhere(fn ($q) => self::range($q->where('currency', $other), $column, $convert($min), $convert($max))));
    }

    private static function range(Builder $query, string $column, int|float|null $min, int|float|null $max): void
    {
        if ($min !== null) {
            $query->where($column, '>=', $min);
        }
        if ($max !== null) {
            $query->where($column, '<=', $max);
        }
    }
}
