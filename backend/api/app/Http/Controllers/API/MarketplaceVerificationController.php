<?php

namespace App\Http\Controllers\API;

use App\Notifications\AccountNotification;
use App\Http\Controllers\Controller;
use App\Models\Lodging;
use App\Models\MarketplaceVerification;
use App\Models\ModerationLog;
use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Models\PropertyOrganizationMember;
use App\Models\User;
use App\Services\MarketplaceVerificationService;
use App\Services\OtpService;
use App\Services\PropertyPublication;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Illuminate\Validation\ValidationException;

class MarketplaceVerificationController extends Controller
{
    public function index(Request $request, MarketplaceVerificationService $verification)
    {
        $user = $request->user();
        $cases = MarketplaceVerification::where('submitted_by', $user->id)
            ->with('evidence:public_id,verification_id')->latest('id')->paginate(20)
            ->through($this->summary(...))
            ->toArray();

        $cases['owner_verified'] = $verification->propertyOwnerApproval($user) !== null;
        $cases['contact_verified'] = [
            'phone' => $verification->verifiedContact($user, 'phone'),
            'email' => $verification->verifiedContact($user, 'email'),
        ];
        $cases['evidence_policy'] = [
            'version' => config('marketplace.consent_version', 'v1'),
            'retention_days' => max(1, (int) config('marketplace.retention_days', 365)),
        ];

        return response()->json($cases)->header('Cache-Control', 'private, no-store');
    }

    public function reviewQueue(Request $request, MarketplaceVerificationService $verification)
    {
        $request->validate(['status' => 'nullable|in:pending,under_review,approved,rejected,expired,suspended',
            'kind' => 'nullable|in:identity,ownership,organization,authorization',
            'property' => 'nullable|uuid|prohibits:lodging', 'lodging' => 'nullable|uuid|prohibits:property']);
        $property = $request->filled('property')
            ? Property::where('public_id', $request->string('property')->toString())->firstOrFail() : null;
        $lodging = $request->filled('lodging')
            ? Lodging::where('public_id', $request->string('lodging')->toString())->firstOrFail() : null;
        $lodgingReviewIds = [];
        if ($lodging) {
            $lodgingReviewIds = array_filter([
                MarketplaceVerification::where('kind', 'identity')->where('submitted_by', $lodging->host_id)->latest('id')->value('id'),
                MarketplaceVerification::where('kind', 'ownership')->where('lodging_id', $lodging->id)->latest('id')->value('id'),
            ]);
        }
        $owner = $property ? User::findOrFail($property->owner_id) : null;
        $identity = $owner ? MarketplaceVerification::where('submitted_by', $owner->id)->where('kind', 'identity')
            ->with('evidence:public_id,verification_id')->latest('id')->first() : null;
        $cases = MarketplaceVerification::query()
            // A property review always resolves its owner's latest identity case,
            // even when an old queue filter would otherwise hide it.
            ->when($property, fn ($query) => $query->whereKey($identity?->id ?? 0))
            ->when($lodging, fn ($query) => $query->whereIn('id', $lodgingReviewIds))
            ->when(! $property && ! $lodging && $request->filled('status'), fn ($query) => $query->where('status', $request->string('status')->toString()))
            ->when(! $property && ! $lodging && $request->filled('kind'), fn ($query) => $query->where('kind', $request->string('kind')->toString()))
            ->whereHas('applicant')
            ->with(['evidence:public_id,verification_id', 'property', 'lodging', 'applicant:id,name,email'])->latest('id')->paginate(20)
            ->through(function (MarketplaceVerification $case): array {
                $listing = $case->property ?? $case->lodging;

                return [
                    ...$this->summary($case),
                    'applicant' => $case->applicant?->only(['id', 'name', 'email']),
                    'listing' => $listing ? [
                        'id' => $listing->public_id, 'title' => $listing->title,
                        'country' => $listing->country, 'city' => $listing->city, 'address' => $listing->address,
                        'latitude' => $listing->latitude, 'longitude' => $listing->longitude,
                    ] : null,
                    'possible_duplicates' => $listing ? $this->duplicateCandidates($listing) : [],
                ];
            });

        $payload = $cases->toArray();
        if ($lodging) {
            $requirements = [];
            try {
                $verification->assertCanPublish($lodging);
            } catch (ValidationException $error) {
                $requirements = $error->errors()['verification'] ?? [];
            }
            $host = User::findOrFail($lodging->host_id);
            $identityVerified = $verification->publicIdentityChecks($lodging)['identity_verified'];
            $ownershipVerified = $verification->ownershipReviewDate($lodging) !== null;
            $payload['lodging_review'] = [
                'host' => $host->only(['id', 'name', 'email', 'status', 'email_verified_at']),
                'lodging' => $lodging->only(['public_id', 'title', 'city', 'country', 'status']),
                'requirements' => $requirements,
                'publication_ready' => $requirements === [],
                'identity_verified' => $identityVerified,
                'ownership_verified' => $ownershipVerified,
                'can_verify_in_person' => $request->user()->hasRole('super_admin')
                    && (int) $host->id !== (int) $request->user()->id && (! $identityVerified || ! $ownershipVerified),
            ];
        }
        if ($owner) {
            $blocker = match (true) {
                $owner->id === $request->user()->id => 'A separate administrator must review your identity evidence.',
                $identity === null => 'The owner has not submitted identity documents. Ask them to open Profile → My owner verification and submit their documents.',
                in_array($identity->status, ['rejected', 'expired', 'suspended'], true) => 'A new identity submission is required. Ask the owner to open Profile → My owner verification and upload their documents again.',
                $identity->subject_fingerprint !== $verification->identityFingerprint($owner) => 'The owner’s identity details changed after submission. Ask them to submit updated identity documents.',
                $identity->status === 'approved' => null,
                ! $identity->evidenceRetained() => 'The evidence retention period has ended. Ask the owner to submit new identity documents.',
                $identity->evidence->isEmpty() => 'No identity documents are attached to this request. Ask the owner to submit their documents.',
                default => null,
            };
            $payload['owner_review'] = [
                'owner' => $owner->only(['id', 'name', 'email', 'phone', 'status', 'email_verified_at']),
                'property' => $property->only(['public_id', 'title', 'city', 'country']),
                'owner_verified' => $verification->propertyOwnerApproval($owner) !== null,
                'can_review' => $blocker === null && in_array($identity?->status, ['pending', 'under_review'], true),
                'can_verify_in_person' => $request->user()->hasRole('super_admin') && (int) $owner->id !== (int) $request->user()->id
                    && ! ($identity && $identity->status === 'approved' && $identity->reviewed_at
                        && $identity->subject_fingerprint === $verification->identityFingerprint($owner)),
                'review_blocker' => $blocker,
            ];
        }

        return response()->json($payload)->header('Cache-Control', 'private, no-store');
    }

    private function duplicateCandidates(Property|Lodging $listing): array
    {
        $hasCoordinates = $listing->latitude !== null && $listing->longitude !== null;
        if (blank($listing->address) && ! $hasCoordinates) {
            return [];
        }

        return $listing->newQuery()->whereKeyNot($listing->id)->where('country', $listing->country)
            ->where(function ($matches) use ($listing, $hasCoordinates) {
                if (filled($listing->address)) {
                    $matches->where(fn ($address) => $address
                        ->whereRaw('LOWER(TRIM(city)) = ?', [Str::lower(trim((string) $listing->city))])
                        ->whereRaw('LOWER(TRIM(address)) = ?', [Str::lower(trim((string) $listing->address))]));
                }
                if ($hasCoordinates) {
                    $matches->orWhere(fn ($location) => $location
                        ->whereBetween('latitude', [$listing->latitude - 0.0002, $listing->latitude + 0.0002])
                        ->whereBetween('longitude', [$listing->longitude - 0.0002, $listing->longitude + 0.0002]));
                }
            })
            ->orderBy('id')->limit(10)->get(['public_id', 'title'])
            ->map(fn ($candidate) => $candidate->only(['public_id', 'title']))->all();
    }

    private function ownedListing(string $kind, string $subject, User $actor, MarketplaceVerificationService $verification): Property|Lodging
    {
        $listing = $kind === 'property'
            ? Property::where('public_id', $subject)->where('owner_id', $actor->id)->firstOrFail()
            : Lodging::where('public_id', $subject)->where('host_id', $actor->id)->firstOrFail();
        if ($listing->property_organization_id) {
            abort_unless($verification->organizationCanList($listing->propertyOrganization, $actor), 403);
        }

        return $listing;
    }

    public function requirements(Request $request, string $kind, string $subject, MarketplaceVerificationService $verification)
    {
        $listing = $this->ownedListing($kind, $subject, $request->user(), $verification);

        return response()->json(['data' => $verification->ownershipRequirements($listing)])
            ->header('Cache-Control', 'private, no-store');
    }

    public function submit(Request $request, MarketplaceVerificationService $verification)
    {
        $data = $request->validate([
            'kind' => 'required|in:identity,property,lodging,organization,authorization',
            'subject' => 'required_unless:kind,identity|nullable|uuid',
            'employee_id' => 'required_if:kind,authorization|integer',
            'consent' => 'accepted',
            'consent_version' => [\Illuminate\Validation\Rule::requiredIf(config('marketplace.consent_version', 'v1') !== 'v1'), 'string', \Illuminate\Validation\Rule::in([config('marketplace.consent_version', 'v1')])],
            'notes' => 'nullable|string|max:1500',
            'documents' => 'required|array|min:1|max:4',
            'documents.*' => 'required|file|mimes:pdf,jpg,jpeg,png|max:5120',
        ]);

        $actor = $request->user();
        abort_if($data['kind'] === 'authorization' && $actor->hasLegacyListingRole(), 403);
        $attrs = ['submitted_by' => $actor->id, 'kind' => $data['kind'], 'notes' => $data['notes'] ?? null, 'consent_version' => config('marketplace.consent_version', 'v1')];
        if ($data['kind'] === 'identity') {
            $attrs['subject_fingerprint'] = $verification->identityFingerprint($actor);
        }
        if (in_array($data['kind'], ['property', 'lodging'], true)) {
            $listing = $this->ownedListing($data['kind'], $data['subject'], $actor, $verification);
            $minimum = $verification->ownershipRequirements($listing)['minimum_documents'];
            if (count($data['documents']) < $minimum) {
                throw ValidationException::withMessages(['documents' => "Select at least {$minimum} supporting documents for this listing."]);
            }
            $attrs[$data['kind'].'_id'] = $listing->id;
            $attrs['kind'] = 'ownership';
            $attrs['subject_fingerprint'] = $verification->listingFingerprint($listing);
        }

        if (in_array($data['kind'], ['organization', 'authorization'], true)) {
            $organization = PropertyOrganization::where('public_id', $data['subject'])
                ->where('representative_id', $actor->id)->firstOrFail();
            $attrs['organization_id'] = $organization->id;
            if ($data['kind'] === 'authorization') {
                $member = $organization->members()->where('user_id', $data['employee_id'])->whereNull('revoked_at')->firstOrFail();
                $attrs['member_id'] = $member->id;
            }
        }

        $diskName = config('marketplace.evidence_disk');
        abort_unless(in_array($diskName, ['private', 'evidence_s3'], true), 503, 'Private evidence storage is unavailable.');
        $disk = Storage::disk($diskName);
        $paths = [];
        try {
            $case = DB::transaction(function () use ($attrs, $data, $disk, $diskName, &$paths) {
                $case = MarketplaceVerification::create($attrs);
                foreach ($data['documents'] as $document) {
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

        AccountNotification::staff(new AccountNotification(
            'verification.submitted', 'Verification awaiting review',
            "{$actor->name} submitted {$this->kindLabel($case->kind)} evidence for review.",
            AccountNotification::target('verification_review', $case->public_id),
        ), exceptUserId: $actor->id);

        return response()->json(['data' => $this->summary($case)], 201)->header('Cache-Control', 'private, no-store');
    }

    public function decide(Request $request, string $id, MarketplaceVerificationService $verification, PropertyPublication $publication)
    {
        $data = $request->validate([
            'status' => 'required|in:under_review,approved,rejected,suspended',
            'reason' => 'required_if:status,rejected,suspended|nullable|string|max:1000',
            'location_confirmed' => 'sometimes|boolean',
            'inspected_on' => 'required_with:inspection_document|nullable|date_format:Y-m-d|before_or_equal:today',
            'inspection_document' => 'required_with:inspected_on|nullable|uuid',
        ]);
        $case = DB::transaction(function () use ($id, $data, $request, $verification, $publication) {
            $case = MarketplaceVerification::where('public_id', $id)->lockForUpdate()->firstOrFail();
            $actor = $request->user();
            $this->requireIndependentReviewer($case, $actor);
            if (in_array($data['status'], ['approved', 'under_review'], true)) {
                abort_unless($case->evidenceRetained(), 409, 'Evidence retention has ended. A new submission is required.');
            }
            $allowed = match ($case->status) {
                'pending' => ['under_review', 'approved', 'rejected'],
                'under_review' => ['approved', 'rejected'],
                'approved' => ['suspended'],
                default => [],
            };
            abort_unless(in_array($data['status'], $allowed, true), 409, 'Invalid verification transition.');
            if ($data['status'] === 'approved' && $case->kind === 'ownership') {
                if (! ($data['location_confirmed'] ?? false)) {
                    throw ValidationException::withMessages(['location_confirmed' => 'Confirm the listing location before approval.']);
                }
                $listing = $case->property ?? $case->lodging;
                abort_unless($listing && $verification->listingFingerprint($listing) === $case->subject_fingerprint,
                    409, 'The listing changed after this evidence was submitted.');
            }
            if ($data['status'] === 'approved' && $case->kind === 'identity') {
                if (! $case->evidence()->exists()) {
                    throw ValidationException::withMessages(['documents' => 'Identity documents are required for document review. Only a super admin can use in-person verification.']);
                }
                $owner = User::findOrFail($case->submitted_by);
                abort_unless($case->subject_fingerprint === $verification->identityFingerprint($owner), 409,
                    'The owner identity changed after this evidence was submitted.');
            }
            $previous = $case->status;
            if (isset($data['inspected_on'])) {
                if ($case->kind !== 'ownership' || $data['status'] !== 'approved'
                    || ! $case->evidence()->where('public_id', $data['inspection_document'])->exists()) {
                    throw ValidationException::withMessages(['inspection_document' => 'Select an inspection report from this ownership case when approving it.']);
                }
                $case->inspected_on = $data['inspected_on'];
                $case->inspection_document = $data['inspection_document'];
            }
            $previousReview = $case->reviewed_at;
            $case->update([
                'status' => $data['status'], 'reviewed_by' => $actor->id,
                'reviewed_at' => now(), 'decision_reason' => $data['reason'] ?? null,
            ]);
            if ($case->status === 'suspended' && $case->kind === 'ownership' && $case->property_id && $previousReview) {
                Property::whereKey($case->property_id)->where('verified_at', $previousReview)->update(['verified_at' => null]);
            }
            $this->audit($case, $actor->id, 'marketplace_verification_reviewed', $previous, $case->status);
            if ($case->kind === 'identity' && in_array($case->status, ['approved', 'suspended'], true)) {
                $publication->ownerDecision(User::findOrFail($case->submitted_by), $actor->id);
            }

            return $case->load('evidence');
        });
        $this->notifyDecision($case);

        return response()->json(['data' => $this->summary($case)]);
    }

    public function download(Request $request, string $id, string $evidence)
    {
        $case = MarketplaceVerification::where('public_id', $id)->firstOrFail();
        $this->requireIndependentReviewer($case, $request->user());
        abort_unless($case->evidenceRetained(), 404);
        $document = $case->evidence()->where('public_id', $evidence)->firstOrFail();
        $contents = Storage::disk($document->disk)->get($document->path);
        abort_if($contents === null, 404);
        $plain = Crypt::decryptString($contents);
        $this->audit($case, $request->user()->id, 'marketplace_evidence_accessed', meta: ['document_id' => $document->public_id]);

        $extension = match ($document->content_type) {
            'application/pdf' => 'pdf',
            'image/jpeg' => 'jpg',
            'image/png' => 'png',
            default => 'bin',
        };

        return response($plain, 200, [
            'Content-Type' => 'application/octet-stream',
            'Content-Disposition' => 'attachment; filename="evidence-'.$document->public_id.'.'.$extension.'"',
            'Cache-Control' => 'no-store',
        ]);
    }

    public function sendContactCode(Request $request, OtpService $otp)
    {
        $channel = $request->validate(['channel' => 'required|in:email'])['channel'];
        $user = $request->user();
        $address = $this->contactAddress($user, $channel);
        try {
            $otp->send($address, 'marketplace_contact_'.$channel.'_'.$user->id);
        } catch (\Exception $error) {
            \Illuminate\Support\Facades\Log::warning('Marketplace verification delivery failed', [
                'channel' => $channel, 'error_type' => $error::class,
            ]);
            abort(503, 'Verification delivery is temporarily unavailable. Please retry.');
        }

        return response()->noContent();
    }

    public function verifyContact(Request $request, OtpService $otp, MarketplaceVerificationService $verification)
    {
        $data = $request->validate(['channel' => 'required|in:email', 'code' => 'required|digits:6']);
        $channel = $data['channel'];
        DB::transaction(function () use ($request, $channel, $data, $otp, $verification): void {
            $user = User::whereKey($request->user()->id)->lockForUpdate()->firstOrFail();
            $address = $this->contactAddress($user, $channel);
            abort_unless($otp->verify($address, 'marketplace_contact_'.$channel.'_'.$user->id, $data['code']), 422, 'Invalid or expired code.');
            $user->forceFill([
                'marketplace_'.$channel.'_proof' => $verification->contactProof($address),
                $channel.'_verified_at' => now(),
            ])->save();
        });

        return response()->noContent();
    }

    private function contactAddress(User $user, string $channel): string
    {
        $address = (string) $user->{$channel};
        $valid = filter_var($address, FILTER_VALIDATE_EMAIL);
        abort_unless($valid, 422, 'Add a valid contact to your profile first.');
        if (! app()->environment('local', 'testing')) {
            $available = $this->deliversMail(config('mail.default'));
            abort_unless($available, 503, 'Contact verification is temporarily unavailable.');
        }

        return $address;
    }

    private function deliversMail(?string $name, array $parents = []): bool
    {
        if (! $name || in_array($name, $parents, true)) {
            return false;
        }
        $mailer = config('mail.mailers.'.$name, []);

        return match ($mailer['transport'] ?? null) {
            null, 'log', 'array' => false,
            'failover', 'roundrobin' => ! empty($mailer['mailers']) && collect($mailer['mailers'])
                ->every(fn ($child) => $this->deliversMail($child, [...$parents, $name])),
            default => true,
        };
    }

    private function requireIndependentReviewer(MarketplaceVerification $case, User $actor): void
    {
        abort_if((int) $case->submitted_by === (int) $actor->id, 403, 'A separate reviewer is required.');
        if ($case->member_id) {
            abort_if(PropertyOrganizationMember::whereKey($case->member_id)->where('user_id', $actor->id)->exists(),
                403, 'A separate reviewer is required for employee authorization.');
        }
        $organizationId = $case->organization_id ?? $case->property?->property_organization_id
            ?? $case->lodging?->property_organization_id;
        if ($organizationId) {
            $affiliated = PropertyOrganization::whereKey($organizationId)->where(function ($query) use ($actor) {
                $query->where('representative_id', $actor->id)
                    ->orWhereHas('members', fn ($members) => $members->where('user_id', $actor->id)->whereNull('revoked_at'));
            })->exists();
            abort_if($affiliated, 403, 'An independent reviewer outside the organization is required.');
        }
    }

    private function summary(MarketplaceVerification $case): array
    {
        return [
            'id' => $case->public_id, 'kind' => $case->kind, 'status' => $case->status,
            'verification_method' => $case->verification_method ?? 'documents',
            'submitted_by' => $case->submitted_by, 'property_id' => $case->property_id,
            'lodging_id' => $case->lodging_id, 'organization_id' => $case->organization_id,
            'member_id' => $case->member_id, 'notes' => $case->notes, 'decision_reason' => $case->decision_reason,
            'documents' => $case->evidenceRetained() ? $case->evidence->pluck('public_id') : [], 'submitted_at' => $case->created_at,
            'reviewed_at' => $case->reviewed_at,
            'expires_at' => $case->status === 'approved' ? $case->reviewed_at?->copy()->addDays((int) config('marketplace.valid_days')) : null,
        ];
    }

    private function audit(MarketplaceVerification $case, int $actor, string $action, ?string $previous = null, ?string $next = null, array $meta = []): void
    {
        ModerationLog::create([
            'moderatable_type' => MarketplaceVerification::class, 'moderatable_id' => $case->id,
            'moderatable_public_id' => $case->public_id, 'performed_by' => $actor,
            'action' => $action, 'previous_status' => $previous, 'new_status' => $next,
            'meta' => $meta,
        ]);
    }

    private function kindLabel(string $kind): string
    {
        return match ($kind) {
            'identity' => 'identity',
            'ownership' => 'ownership',
            'organization' => 'organization',
            'authorization' => 'staff authorization',
            default => $kind,
        };
    }

    /** Tells the applicant about a decision on their evidence. */
    private function notifyDecision(MarketplaceVerification $case): void
    {
        $label = $this->kindLabel($case->kind);
        $reason = $case->decision_reason ? " Reason: {$case->decision_reason}" : '';
        [$type, $title, $body] = match ($case->status) {
            'under_review' => ['verification.under_review', 'Verification under review', "An administrator is reviewing your {$label} evidence."],
            'approved' => ['verification.approved', 'Verification approved', $case->kind === 'identity'
                ? 'Your owner verification is approved. Eligible pending properties are published automatically.'
                : "Your {$label} verification is approved."],
            'rejected' => ['verification.rejected', 'Verification not approved', "Your {$label} evidence was not approved.{$reason}"],
            'suspended' => ['verification.suspended', 'Verification suspended', "Your {$label} verification was suspended.{$reason}"],
            default => [null, null, null],
        };
        if ($type !== null) {
            AccountNotification::send(User::find($case->submitted_by), new AccountNotification(
                $type, $title, $body, AccountNotification::target('verification', $case->public_id),
            ));
        }
    }
}
