<?php

namespace App\Actions\Verification;

use App\Data\VerificationSubmission;
use App\Models\MarketplaceVerification;
use App\Models\PropertyOrganization;
use App\Models\User;
use App\Notifications\AccountNotification;
use App\Services\MarketplaceVerificationService;
use Illuminate\Contracts\Filesystem\Filesystem;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;

/**
 * Opens a verification case with encrypted evidence on private storage and
 * asks staff to review it.
 */
class SubmitVerificationAction
{
    public function __construct(
        private readonly MarketplaceVerificationService $verification,
        private readonly FindOwnedListingAction $findOwnedListingAction,
    ) {}

    public function __invoke(User $applicant, VerificationSubmission $submission): MarketplaceVerification
    {
        abort_if($submission->kind === 'authorization' && $applicant->hasLegacyListingRole(), 403);
        $attributes = $this->caseAttributes($applicant, $submission);

        $diskName = config('marketplace.evidence_disk');
        abort_unless(in_array($diskName, ['private', 'evidence_s3'], true), 503, 'Private evidence storage is unavailable.');
        $case = $this->storeCase($attributes, $submission, Storage::disk($diskName), $diskName);

        AccountNotification::staff(new AccountNotification(
            'verification.submitted', 'Verification awaiting review',
            "{$applicant->name} submitted {$case->kindLabel()} evidence for review.",
            AccountNotification::target('verification_review', $case->public_id),
        ), exceptUserId: $applicant->id);

        return $case;
    }

    /** @return array<string, mixed> */
    private function caseAttributes(User $applicant, VerificationSubmission $submission): array
    {
        $attributes = [
            'submitted_by' => $applicant->id, 'kind' => $submission->kind, 'notes' => $submission->notes,
            'consent_version' => config('marketplace.consent_version', 'v1'),
        ];
        if ($submission->kind === 'identity') {
            $attributes['subject_fingerprint'] = $this->verification->identityFingerprint($applicant);
        }
        if (in_array($submission->kind, ['property', 'lodging'], true)) {
            $listing = ($this->findOwnedListingAction)($submission->kind, (string) $submission->subject, $applicant);
            $minimum = $this->verification->ownershipRequirements($listing)['minimum_documents'];
            if (count($submission->documents) < $minimum) {
                throw ValidationException::withMessages(['documents' => "Select at least {$minimum} supporting documents for this listing."]);
            }
            $attributes[$submission->kind.'_id'] = $listing->id;
            $attributes['kind'] = 'ownership';
            $attributes['subject_fingerprint'] = $this->verification->listingFingerprint($listing);
        }
        if (in_array($submission->kind, ['organization', 'authorization'], true)) {
            $organization = PropertyOrganization::where('public_id', $submission->subject)
                ->where('representative_id', $applicant->id)->firstOrFail();
            $attributes['organization_id'] = $organization->id;
            if ($submission->kind === 'authorization') {
                $member = $organization->members()->where('user_id', $submission->employeeId)->active()->firstOrFail();
                $attributes['member_id'] = $member->id;
            }
        }

        return $attributes;
    }

    /**
     * Files are written as the case is created; if anything fails, every file
     * already written is deleted again, since the rollback cannot undo them.
     *
     * @param  array<string, mixed>  $attributes
     */
    private function storeCase(array $attributes, VerificationSubmission $submission, Filesystem $disk, string $diskName): MarketplaceVerification
    {
        $paths = [];
        try {
            return DB::transaction(function () use ($attributes, $submission, $disk, $diskName, &$paths) {
                $case = MarketplaceVerification::create($attributes);
                foreach ($submission->documents as $document) {
                    $path = 'marketplace-evidence/'.Str::uuid().'.encrypted';
                    $paths[] = $path;
                    $contents = $document->get();
                    if ($contents === false || ! $disk->put($path, Crypt::encryptString($contents), 'private')) {
                        abort(503, 'Evidence could not be stored. Please retry.');
                    }
                    $case->evidence()->create(['disk' => $diskName, 'path' => $path, 'content_type' => $document->getMimeType()]);
                }

                return $case->load('evidence');
            });
        } catch (\Throwable $error) {
            $disk->delete($paths);
            throw $error;
        }
    }
}
