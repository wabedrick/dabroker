<?php

namespace App\Actions\Verification;

use App\Models\MarketplaceEvidence;
use App\Models\MarketplaceVerification;
use App\Models\User;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\Storage;

/** Decrypts one evidence document for an independent reviewer and logs the access. */
class OpenVerificationEvidenceAction
{
    public function __construct(
        private readonly EnsureIndependentReviewerAction $ensureIndependentReviewerAction,
        private readonly RecordVerificationAuditAction $recordVerificationAuditAction,
    ) {}

    /** @return array{0: MarketplaceEvidence, 1: string} the document and its decrypted contents */
    public function __invoke(MarketplaceVerification $case, string $documentPublicId, User $reviewer): array
    {
        ($this->ensureIndependentReviewerAction)($case, $reviewer);
        abort_unless($case->evidenceRetained(), 404);
        $document = $case->evidence()->where('public_id', $documentPublicId)->firstOrFail();
        $contents = Storage::disk($document->disk)->get($document->path);
        abort_if($contents === null, 404);
        $plain = Crypt::decryptString($contents);
        ($this->recordVerificationAuditAction)($case, $reviewer->id, 'marketplace_evidence_accessed', meta: ['document_id' => $document->public_id]);

        return [$document, $plain];
    }
}
