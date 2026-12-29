<?php

namespace App\Data;

/** Validated details for a new account. */
final class Registration
{
    /** @param  array<string, mixed>|null  $metadata */
    public function __construct(
        public readonly string $name,
        public readonly string $email,
        public readonly string $password,
        public readonly string $preferredRole,
        public readonly ?string $phone,
        public readonly ?string $countryCode,
        public readonly ?string $bio,
        public readonly ?array $metadata,
        public readonly ?string $acceptedPolicyVersion = null,
    ) {}

    /** @param  array<string, mixed>  $validated */
    public static function fromValidated(array $validated): self
    {
        return new self(
            name: $validated['name'],
            email: $validated['email'],
            password: $validated['password'],
            preferredRole: $validated['preferred_role'] ?? 'buyer',
            phone: $validated['phone'] ?? null,
            countryCode: $validated['country_code'] ?? null,
            bio: $validated['bio'] ?? null,
            metadata: $validated['metadata'] ?? null,
            acceptedPolicyVersion: $validated['accepted_policy_version'] ?? null,
        );
    }
}
