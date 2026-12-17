<?php

namespace App\Http\Controllers\API;

use App\Notifications\AccountNotification;
use App\Http\Controllers\Controller;
use App\Models\Lodging;
use App\Models\MarketplaceVerification;
use App\Models\ModerationLog;
use App\Models\PropertyOrganization;
use App\Models\User;
use App\Services\MarketplaceVerificationService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class SuperAdminLodgingVerificationController extends Controller
{
    public function __invoke(Request $request, Lodging $lodging, MarketplaceVerificationService $verification)
    {
        abort_unless($request->user()->hasRole('super_admin'), 403, 'Only a super admin can verify a lodging in person.');
        abort_if((int) $lodging->host_id === (int) $request->user()->id, 403, 'A separate super admin must verify your lodging.');
        $data = $request->validate([
            'reason' => 'required|string|min:10|max:1000',
            'in_person_confirmed' => 'required|accepted',
            'location_confirmed' => 'required|accepted',
        ]);
        $reason = trim($data['reason']);
        abort_if(mb_strlen($reason) < 10, 422, 'Describe the in-person review in at least 10 characters.');

        $case = DB::transaction(function () use ($lodging, $request, $verification, $reason) {
            $current = Lodging::whereKey($lodging->id)->lockForUpdate()->firstOrFail();
            $host = User::whereKey($current->host_id)->lockForUpdate()->firstOrFail();
            abort_if((int) $host->id === (int) $request->user()->id, 403, 'A separate super admin must verify your lodging.');
            if ($current->property_organization_id) {
                $affiliated = PropertyOrganization::whereKey($current->property_organization_id)->where(function ($query) use ($request) {
                    $query->where('representative_id', $request->user()->id)
                        ->orWhereHas('members', fn ($members) => $members->where('user_id', $request->user()->id)->whereNull('revoked_at'));
                })->exists();
                abort_if($affiliated, 403, 'An independent reviewer outside the organization is required.');
            }
            foreach (['identity', 'ownership'] as $kind) {
                $query = MarketplaceVerification::where('kind', $kind);
                if ($kind === 'ownership') {
                    $query->where('lodging_id', $current->id);
                } else {
                    $query->where('submitted_by', $host->id);
                }
                $latest = $query->latest('id')->first();
                $fingerprint = $kind === 'identity' ? $verification->identityFingerprint($host) : $verification->listingFingerprint($current);
                if ($latest && $latest->status === 'approved' && $latest->reviewed_at
                    && (int) $latest->submitted_by === (int) $host->id
                    && $latest->subject_fingerprint === $fingerprint
                    && $latest->reviewed_at->copy()->addDays((int) config('marketplace.valid_days', 365))->isFuture()) {
                    $case = $latest;

                    continue;
                }
                $case = MarketplaceVerification::create([
                    'kind' => $kind, 'submitted_by' => $host->id,
                    'lodging_id' => $kind === 'ownership' ? $current->id : null,
                    'verification_method' => 'in_person', 'status' => 'approved',
                    'subject_fingerprint' => $fingerprint,
                    'reviewed_by' => $request->user()->id, 'reviewed_at' => now(),
                    'decision_reason' => $reason, 'consent_version' => 'not-applicable',
                ]);
                ModerationLog::create([
                    'moderatable_type' => MarketplaceVerification::class, 'moderatable_id' => $case->id,
                    'moderatable_public_id' => $case->public_id, 'performed_by' => $request->user()->id,
                    'action' => $kind === 'identity' ? 'owner_verified_in_person' : 'lodging_verified_in_person',
                    'previous_status' => $latest?->status, 'new_status' => 'approved', 'reason' => $reason,
                    'meta' => ['owner_id' => $host->id, 'lodging_id' => $current->public_id,
                        'verification_method' => 'in_person', 'location_confirmed' => true, 'supersedes' => $latest?->public_id],
                ]);
            }

            return $case;
        }, 3);

        AccountNotification::send($lodging->host, new AccountNotification(
            'verification.approved', 'Lodging verified',
            "An administrator verified your identity and ownership of \"{$lodging->title}\" in person. It still needs listing approval before guests can book.",
            AccountNotification::target('lodging', $lodging->public_id),
        ));

        return response()->json(['message' => 'Host identity and lodging ownership review are complete.',
            'data' => ['id' => $case->public_id, 'status' => $case->status]])->header('Cache-Control', 'private, no-store');
    }
}
