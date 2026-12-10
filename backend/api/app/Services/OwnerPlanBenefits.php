<?php

namespace App\Services;

class OwnerPlanBenefits
{
    public static function features(array $terms, ?string $code): array
    {
        $features = $terms['features'] ?? [];
        // Correct the original higher-tier omission, including historical snapshots.
        // Financial snapshots and the account's purchased dates remain untouched.
        if (in_array($code, ['professional-landlord', 'enterprise'], true)) {
            $features = [...$features, 'basic_statistics', 'advanced_statistics'];
        }

        return array_values(array_unique($features));
    }

    public static function available(array $terms, ?string $code): array
    {
        // Preserve configured entitlements, but only advertise implemented experiences.
        return array_values(array_intersect(['basic_statistics', 'advanced_statistics'], self::features($terms, $code)));
    }
}
