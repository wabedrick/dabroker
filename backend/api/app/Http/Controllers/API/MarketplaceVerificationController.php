<?php

namespace App\Http\Controllers\API;

use App\Actions\Verification\ConfirmContactAction;
use App\Actions\Verification\DecideVerificationAction;
use App\Actions\Verification\FindOwnedListingAction;
use App\Actions\Verification\OpenVerificationEvidenceAction;
use App\Actions\Verification\SendContactCodeAction;
use App\Actions\Verification\SubmitVerificationAction;
use App\Data\VerificationDecision;
use App\Data\VerificationSubmission;
use App\Http\Controllers\Controller;
use App\Models\Lodging;
use App\Models\MarketplaceVerification;
use App\Models\Property;
use App\Models\User;
use App\Services\MarketplaceVerificationService;
use Illuminate\Http\Request;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;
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

    public function requirements(Request $request, string $kind, string $subject, MarketplaceVerificationService $verification, FindOwnedListingAction $findOwnedListingAction)
    {
        $listing = $findOwnedListingAction($kind, $subject, $request->user());

        return response()->json(['data' => $verification->ownershipRequirements($listing)])
            ->header('Cache-Control', 'private, no-store');
    }

    public function submit(Request $request, SubmitVerificationAction $submitVerificationAction)
    {
        $data = $request->validate([
            'kind' => 'required|in:identity,property,lodging,organization,authorization',
            'subject' => 'required_unless:kind,identity|nullable|uuid',
            'employee_id' => 'required_if:kind,authorization|integer',
            'consent' => 'accepted',
            'consent_version' => [Rule::requiredIf(config('marketplace.consent_version', 'v1') !== 'v1'), 'string', Rule::in([config('marketplace.consent_version', 'v1')])],
            'notes' => 'nullable|string|max:1500',
            'documents' => 'required|array|min:1|max:4',
            'documents.*' => 'required|file|mimes:pdf,jpg,jpeg,png|max:5120',
        ]);
        $case = $submitVerificationAction($request->user(), VerificationSubmission::fromValidated($data));

        return response()->json(['data' => $this->summary($case)], 201)->header('Cache-Control', 'private, no-store');
    }

    public function decide(Request $request, string $id, DecideVerificationAction $decideVerificationAction)
    {
        $data = $request->validate([
            'status' => 'required|in:under_review,approved,rejected,suspended',
            'reason' => 'required_if:status,rejected,suspended|nullable|string|max:1000',
            'location_confirmed' => 'sometimes|boolean',
            'inspected_on' => 'required_with:inspection_document|nullable|date_format:Y-m-d|before_or_equal:today',
            'inspection_document' => 'required_with:inspected_on|nullable|uuid',
        ]);
        $case = $decideVerificationAction($id, $request->user(), VerificationDecision::fromValidated($data));

        return response()->json(['data' => $this->summary($case)]);
    }

    public function download(Request $request, string $id, string $evidence, OpenVerificationEvidenceAction $openVerificationEvidenceAction)
    {
        $case = MarketplaceVerification::where('public_id', $id)->firstOrFail();
        [$document, $plain] = $openVerificationEvidenceAction($case, $evidence, $request->user());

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

    public function sendContactCode(Request $request, SendContactCodeAction $sendContactCodeAction)
    {
        $channel = $request->validate(['channel' => 'required|in:email'])['channel'];
        $sendContactCodeAction($request->user(), $channel);

        return response()->noContent();
    }

    public function verifyContact(Request $request, ConfirmContactAction $confirmContactAction)
    {
        $data = $request->validate(['channel' => 'required|in:email', 'code' => 'required|digits:6']);
        $confirmContactAction($request->user(), $data['channel'], $data['code']);

        return response()->noContent();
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
}
