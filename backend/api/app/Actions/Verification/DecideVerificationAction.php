<?php

namespace App\Actions\Verification;

use App\Data\VerificationDecision;
use App\Models\MarketplaceVerification;
use App\Models\Property;
use App\Models\User;
use App\Services\MarketplaceVerificationService;
use App\Services\PropertyPublication;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

/** Records a reviewer's decision on a verification case and tells the applicant. */
class DecideVerificationAction
{
    /** Decisions each status may move to. */
    private const TRANSITIONS = [
        'pending' => ['under_review', 'approved', 'rejected'],
        'under_review' => ['approved', 'rejected'],
        'approved' => ['suspended'],
    ];

    public function __construct(
        private readonly MarketplaceVerificationService $verification,
        private readonly PropertyPublication $publication,
        private readonly EnsureIndependentReviewerAction $ensureIndependentReviewerAction,
        private readonly RecordVerificationAuditAction $recordVerificationAuditAction,
        private readonly NotifyVerificationDecisionAction $notifyVerificationDecisionAction,
    ) {}

    public function __invoke(string $casePublicId, User $reviewer, VerificationDecision $decision): MarketplaceVerification
    {
        $case = DB::transaction(function () use ($casePublicId, $reviewer, $decision): MarketplaceVerification {
            $case = MarketplaceVerification::where('public_id', $casePublicId)->lockForUpdate()->firstOrFail();
            $this->guard($case, $reviewer, $decision);

            $previousStatus = $case->status;
            $previousReview = $case->reviewed_at;
            if ($decision->inspectedOn !== null) {
                $case->inspected_on = $decision->inspectedOn;
                $case->inspection_document = $decision->inspectionDocument;
            }
            $case->update([
                'status' => $decision->status, 'reviewed_by' => $reviewer->id,
                'reviewed_at' => now(), 'decision_reason' => $decision->reason,
            ]);
            if ($case->status === 'suspended' && $case->kind === 'ownership' && $case->property_id && $previousReview) {
                Property::whereKey($case->property_id)->where('verified_at', $previousReview)->update(['verified_at' => null]);
            }
            ($this->recordVerificationAuditAction)($case, $reviewer->id, 'marketplace_verification_reviewed', $previousStatus, $case->status);
            if ($case->kind === 'identity' && in_array($case->status, ['approved', 'suspended'], true)) {
                $this->publication->ownerDecision(User::findOrFail($case->submitted_by), $reviewer->id);
            }

            return $case->load('evidence');
        });
        ($this->notifyVerificationDecisionAction)($case);

        return $case;
    }

    private function guard(MarketplaceVerification $case, User $reviewer, VerificationDecision $decision): void
    {
        ($this->ensureIndependentReviewerAction)($case, $reviewer);
        if (in_array($decision->status, ['approved', 'under_review'], true)) {
            abort_unless($case->evidenceRetained(), 409, 'Evidence retention has ended. A new submission is required.');
        }
        abort_unless(in_array($decision->status, self::TRANSITIONS[$case->status] ?? [], true), 409, 'Invalid verification transition.');
        if ($decision->status === 'approved' && $case->kind === 'ownership') {
            if (! $decision->locationConfirmed) {
                throw ValidationException::withMessages(['location_confirmed' => 'Confirm the listing location before approval.']);
            }
            $listing = $case->property ?? $case->lodging;
            abort_unless($listing && $this->verification->listingFingerprint($listing) === $case->subject_fingerprint,
                409, 'The listing changed after this evidence was submitted.');
        }
        if ($decision->status === 'approved' && $case->kind === 'identity') {
            if (! $case->evidence()->exists()) {
                throw ValidationException::withMessages(['documents' => 'Identity documents are required for document review. Only a super admin can use in-person verification.']);
            }
            $owner = User::findOrFail($case->submitted_by);
            abort_unless($case->subject_fingerprint === $this->verification->identityFingerprint($owner), 409,
                'The owner identity changed after this evidence was submitted.');
        }
        if ($decision->inspectedOn !== null && ($case->kind !== 'ownership' || $decision->status !== 'approved'
            || ! $case->evidence()->where('public_id', $decision->inspectionDocument)->exists())) {
            throw ValidationException::withMessages(['inspection_document' => 'Select an inspection report from this ownership case when approving it.']);
        }
    }
}
