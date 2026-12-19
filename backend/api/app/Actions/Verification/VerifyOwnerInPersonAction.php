<?php

namespace App\Actions\Verification;

use App\Enums\PropertyStatus;
use App\Models\MarketplaceVerification;
use App\Models\ModerationLog;
use App\Models\Property;
use App\Models\User;
use App\Notifications\AccountNotification;
use App\Services\MarketplaceVerificationService;
use App\Services\PropertyPublication;
use Illuminate\Support\Facades\DB;

/**
 * Records a super admin's in-person check of a property owner's identity and
 * publishes the owner's eligible pending listings. A retry reuses the review.
 */
final class VerifyOwnerInPersonAction
{
    public function __construct(
        private MarketplaceVerificationService $verification,
        private PropertyPublication $publication,
    ) {}

    public function __invoke(User $superAdmin, Property $property, string $reason): MarketplaceVerification
    {
        $reason = trim($reason);
        abort_if(mb_strlen($reason) < 10, 422, 'Describe the in-person review in at least 10 characters.');

        $case = DB::transaction(function () use ($superAdmin, $property, $reason) {
            // Match publication's lock order so concurrent reviews serialize per owner.
            Property::where('owner_id', $property->owner_id)
                ->whereIn('status', [PropertyStatus::Pending, PropertyStatus::Approved])
                ->orderBy('id')->lockForUpdate()->get(['id']);
            $owner = User::whereKey($property->owner_id)->lockForUpdate()->firstOrFail();
            $latest = MarketplaceVerification::where('kind', 'identity')->where('submitted_by', $owner->id)->latest('id')->first();
            $fingerprint = $this->verification->identityFingerprint($owner);
            if ($latest && $latest->status === 'approved' && $latest->reviewed_at && $latest->subject_fingerprint === $fingerprint) {
                return $latest; // A retry must not manufacture a second review or audit entry.
            }
            $case = MarketplaceVerification::create([
                'kind' => 'identity', 'submitted_by' => $owner->id,
                'verification_method' => 'in_person', 'status' => 'approved',
                'subject_fingerprint' => $fingerprint,
                'reviewed_by' => $superAdmin->id, 'reviewed_at' => now(),
                'decision_reason' => $reason, 'consent_version' => 'not-applicable',
            ]);
            ModerationLog::create([
                'moderatable_type' => MarketplaceVerification::class, 'moderatable_id' => $case->id,
                'moderatable_public_id' => $case->public_id, 'performed_by' => $superAdmin->id,
                'action' => 'owner_verified_in_person', 'previous_status' => $latest?->status,
                'new_status' => 'approved', 'reason' => $reason,
                'meta' => ['owner_id' => $owner->id, 'property_id' => $property->public_id,
                    'verification_method' => 'in_person', 'supersedes' => $latest?->public_id],
            ]);
            $this->publication->ownerDecision($owner, $superAdmin->id);

            return $case;
        }, 3);

        AccountNotification::send($property->owner, new AccountNotification(
            'verification.approved', 'Owner verified',
            'An administrator verified your owner account in person. Eligible pending properties are published automatically.',
            AccountNotification::target('verification', $case->public_id),
        ));

        return $case;
    }
}
