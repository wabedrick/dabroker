<?php

namespace App\Http\Controllers\API;

use App\Notifications\AccountNotification;
use App\Enums\PropertyStatus;
use App\Http\Controllers\Controller;
use App\Models\MarketplaceVerification;
use App\Models\ModerationLog;
use App\Models\Property;
use App\Models\User;
use App\Services\MarketplaceVerificationService;
use App\Services\PropertyPublication;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class SuperAdminOwnerVerificationController extends Controller
{
    public function __invoke(Request $request, Property $property, MarketplaceVerificationService $verification, PropertyPublication $publication)
    {
        abort_unless($request->user()->hasRole('super_admin'), 403, 'Only a super admin can verify an owner in person.');
        abort_if((int) $property->owner_id === (int) $request->user()->id, 403, 'A separate super admin must verify your owner account.');
        $data = $request->validate([
            'reason' => 'required|string|min:10|max:1000',
            'in_person_confirmed' => 'required|accepted',
        ]);
        $reason = trim($data['reason']);
        abort_if(mb_strlen($reason) < 10, 422, 'Describe the in-person review in at least 10 characters.');

        $case = DB::transaction(function () use ($property, $request, $verification, $publication, $reason) {
            // Match publication's lock order so concurrent reviews serialize per owner.
            Property::where('owner_id', $property->owner_id)
                ->whereIn('status', [PropertyStatus::Pending, PropertyStatus::Approved])
                ->orderBy('id')->lockForUpdate()->get(['id']);
            $owner = User::whereKey($property->owner_id)->lockForUpdate()->firstOrFail();
            $latest = MarketplaceVerification::where('kind', 'identity')->where('submitted_by', $owner->id)->latest('id')->first();
            $fingerprint = $verification->identityFingerprint($owner);
            if ($latest && $latest->status === 'approved' && $latest->reviewed_at && $latest->subject_fingerprint === $fingerprint) {
                return $latest; // A retry must not manufacture a second review or audit entry.
            }
            $case = MarketplaceVerification::create([
                'kind' => 'identity', 'submitted_by' => $owner->id,
                'verification_method' => 'in_person', 'status' => 'approved',
                'subject_fingerprint' => $fingerprint,
                'reviewed_by' => $request->user()->id, 'reviewed_at' => now(),
                'decision_reason' => $reason, 'consent_version' => 'not-applicable',
            ]);
            ModerationLog::create([
                'moderatable_type' => MarketplaceVerification::class, 'moderatable_id' => $case->id,
                'moderatable_public_id' => $case->public_id, 'performed_by' => $request->user()->id,
                'action' => 'owner_verified_in_person', 'previous_status' => $latest?->status,
                'new_status' => 'approved', 'reason' => $reason,
                'meta' => ['owner_id' => $owner->id, 'property_id' => $property->public_id,
                    'verification_method' => 'in_person', 'supersedes' => $latest?->public_id],
            ]);
            $publication->ownerDecision($owner, $request->user()->id);

            return $case;
        }, 3);

        AccountNotification::send($property->owner, new AccountNotification(
            'verification.approved', 'Owner verified',
            'An administrator verified your owner account in person. Eligible pending properties are published automatically.',
            AccountNotification::target('verification', $case->public_id),
        ));

        return response()->json(['message' => 'Owner identity review is complete.',
            'data' => ['id' => $case->public_id, 'status' => $case->status, 'verification_method' => $case->verification_method]])
            ->header('Cache-Control', 'private, no-store');
    }
}
