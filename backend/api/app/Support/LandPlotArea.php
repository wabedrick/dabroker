<?php

namespace App\Support;

final class LandPlotArea
{
    public const MINIMUM_SQM = 450;

    public const SQM_PER_UNIT = ['sqm' => 1, 'sqft' => 0.09290304, 'acres' => 4046.8564224, 'hectares' => 10000];

    public static function isUganda(mixed $country): bool
    {
        return is_string($country) && in_array(strtolower(trim($country)), ['uganda', 'ug', 'uga', 'republic of uganda'], true);
    }

    /** Round upwards to the database's eight decimal places, never below 450 m². */
    public static function minimum(string $unit): ?float
    {
        return isset(self::SQM_PER_UNIT[$unit])
            ? ceil(self::MINIMUM_SQM / self::SQM_PER_UNIT[$unit] * 100000000) / 100000000
            : null;
    }

    public static function message(string $unit): string
    {
        $minimum = rtrim(rtrim(number_format(self::minimum($unit) ?? self::MINIMUM_SQM, 8, '.', ''), '0'), '.');

        return "Uganda land must be at least 450 m². Enter at least {$minimum} {$unit}.";
    }
}
