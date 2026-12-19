<?php

namespace App\Data;

/** A reviewer's validated decision on a marketplace verification case. */
final class VerificationDecision
{
    /** @param  'under_review'|'approved'|'rejected'|'suspended'  $status */
    public function __construct(
        public readonly string $status,
        public readonly ?string $reason,
        public readonly bool $locationConfirmed,
        public readonly ?string $inspectedOn,
        public readonly ?string $inspectionDocument,
    ) {}

    /** @param  array<string, mixed>  $validated */
    public static function fromValidated(array $validated): self
    {
        return new self(
            status: $validated['status'],
            reason: $validated['reason'] ?? null,
            locationConfirmed: (bool) ($validated['location_confirmed'] ?? false),
            inspectedOn: $validated['inspected_on'] ?? null,
            inspectionDocument: $validated['inspection_document'] ?? null,
        );
    }
}
