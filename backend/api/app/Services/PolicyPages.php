<?php

namespace App\Services;

/** Decides whether the policy pages may be shown and relied on. */
class PolicyPages
{
    /** Details only the owner knows, by the setting that holds them. */
    private const REQUIRED = [
        'legal_name' => 'LEGAL_NAME',
        'legal_address' => 'LEGAL_ADDRESS',
        'service_providers' => 'LEGAL_SERVICE_PROVIDERS',
        'support_email' => 'SUPPORT_EMAIL',
    ];

    /** @return list<string> The settings the owner still has to fill in. */
    public function missing(): array
    {
        return array_values(array_filter(self::REQUIRED, fn (string $setting, string $key): bool => blank(config("policies.{$key}")), ARRAY_FILTER_USE_BOTH));
    }

    /** The owner approved exactly this version, and nothing in it is unknown. */
    public function published(): bool
    {
        return $this->missing() === []
            && hash_equals((string) config('policies.version'), (string) config('policies.approved_version'));
    }
}
