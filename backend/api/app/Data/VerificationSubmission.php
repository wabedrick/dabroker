<?php

namespace App\Data;

use Illuminate\Http\UploadedFile;

/** Validated evidence an account submits for marketplace verification. */
final class VerificationSubmission
{
    /**
     * @param  'identity'|'property'|'lodging'|'organization'|'authorization'  $kind
     * @param  list<UploadedFile>  $documents
     */
    public function __construct(
        public readonly string $kind,
        public readonly ?string $subject,
        public readonly ?int $employeeId,
        public readonly ?string $notes,
        public readonly array $documents,
    ) {}

    /** @param  array<string, mixed>  $validated */
    public static function fromValidated(array $validated): self
    {
        return new self(
            kind: $validated['kind'],
            subject: $validated['subject'] ?? null,
            employeeId: isset($validated['employee_id']) ? (int) $validated['employee_id'] : null,
            notes: $validated['notes'] ?? null,
            documents: array_values($validated['documents']),
        );
    }
}
