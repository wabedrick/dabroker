<?php

namespace App\Services;

use App\Enums\MarketplaceFeature;
use App\Models\MarketplaceFeatureFlag;

class MarketplaceRollout
{
    public const GLOBAL = 'global';

    /** Caller supplies an active, configured market code. */
    public function enabled(MarketplaceFeature $feature, string $country): bool
    {
        if ($feature->locked()) {
            return false;
        }
        $values = MarketplaceFeatureFlag::where('feature', $feature->value)
            ->whereIn('scope', [self::GLOBAL, $country])->pluck('enabled', 'scope');

        return (bool) ($values[$country] ?? $values[self::GLOBAL] ?? $feature->defaultEnabled());
    }

    /** @return array<string, bool> */
    public function forCountry(string $country): array
    {
        $flags = MarketplaceFeatureFlag::whereIn('scope', [self::GLOBAL, $country])->get()->groupBy('scope');
        $global = $flags->get(self::GLOBAL, collect())->pluck('enabled', 'feature');
        $local = $flags->get($country, collect())->pluck('enabled', 'feature');
        $result = [];
        foreach (MarketplaceFeature::cases() as $feature) {
            $result[$feature->value] = ! $feature->locked() && (bool) ($local[$feature->value] ?? $global[$feature->value] ?? $feature->defaultEnabled());
        }

        return $result;
    }
}
