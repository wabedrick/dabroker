<?php

namespace App\Actions\Verification;

use App\Models\Lodging;
use App\Models\MarketplaceVerification;
use App\Models\ModerationLog;
use App\Models\PropertyOrganization;
use App\Models\User;
use App\Notifications\AccountNotification;
use App\Services\MarketplaceVerificationService;
use Illuminate\Support\Facades\DB;

/**
 * Records a super admin's in-person check of a host's identity and of the
 * lodging's ownership. A current approval for either one is reused.
 */
final class VerifyLodgingInPersonAction
{
    public function __construct(private MarketplaceVerificationService $verification) {}

    public function __invoke(User $superAdmin, Lodging $lodging, string $reason): MarketplaceVerification
    {
        $reason = trim($reason);
        abort_if(mb_strlen($reason) < 10, 422, 'Describe the in-person review in at least 10 characters.');

        $case = DB::transaction(function () use ($superAdmin, $lodging, $reason) {
            $current = Lodging::whereKey($lodging->id)->lockForUpdate()->firstOrFail();
            $host = User::whereKey($current->host_id)->lockForUpdate()->firstOrFail();
            abort_if((int) $host->id === (int) $superAdmin->id, 403, 'A separate super admin must verify your lodging.');
            if ($current->property_organization_id) {
                abort_if(PropertyOrganization::whereKey($current->property_organization_id)->affiliatedWith($superAdmin->id)->exists(),
                    403, 'An independent reviewer outside the organization is required.');
            }
            foreach (['identity', 'ownership'] as $kind) {
                $case = $this->verify($superAdmin, $current, $host, $kind, $reason);
            }

            return $case;
        }, 3);

        AccountNotification::send($lodging->host, new AccountNotification(
            'verification.approved', 'Lodging verified',
            "An administrator verified your identity and ownership of \"{$lodging->title}\" in person. It still needs listing approval before guests can book.",
            AccountNotification::target('lodging', $lodging->public_id),
        ));

        return $case;
    }

    private function verify(User $superAdmin, Lodging $lodging, User $host, string $kind, string $reason): MarketplaceVerification
    {
        $latest = MarketplaceVerification::where('kind', $kind)
            ->when($kind === 'ownership',
                fn ($q) => $q->where('lodging_id', $lodging->id),
                fn ($q) => $q->where('submitted_by', $host->id))
            ->latest('id')->first();
        $fingerprint = $kind === 'identity'
            ? $this->verification->identityFingerprint($host)
            : $this->verification->listingFingerprint($lodging);
        if ($latest && $latest->status === 'approved' && $latest->reviewed_at
            && (int) $latest->submitted_by === (int) $host->id
            && $latest->subject_fingerprint === $fingerprint
            && $latest->reviewed_at->copy()->addDays((int) config('marketplace.valid_days', 365))->isFuture()) {
            return $latest;
        }
        $case = MarketplaceVerification::create([
            'kind' => $kind, 'submitted_by' => $host->id,
            'lodging_id' => $kind === 'ownership' ? $lodging->id : null,
            'verification_method' => 'in_person', 'status' => 'approved',
            'subject_fingerprint' => $fingerprint,
            'reviewed_by' => $superAdmin->id, 'reviewed_at' => now(),
            'decision_reason' => $reason, 'consent_version' => 'not-applicable',
        ]);
        ModerationLog::create([
            'moderatable_type' => MarketplaceVerification::class, 'moderatable_id' => $case->id,
            'moderatable_public_id' => $case->public_id, 'performed_by' => $superAdmin->id,
            'action' => $kind === 'identity' ? 'owner_verified_in_person' : 'lodging_verified_in_person',
            'previous_status' => $latest?->status, 'new_status' => 'approved', 'reason' => $reason,
            'meta' => ['owner_id' => $host->id, 'lodging_id' => $lodging->public_id,
                'verification_method' => 'in_person', 'location_confirmed' => true, 'supersedes' => $latest?->public_id],
        ]);

        return $case;
    }
}
