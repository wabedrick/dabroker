<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Models\Lodging;
use App\Models\MarketplaceVerification;
use App\Models\ModerationLog;
use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Models\User;
use App\Services\MarketplaceVerificationService;
use App\Services\OtpService;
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

        $cases['contact_verified'] = [
            'phone' => $verification->verifiedContact($user, 'phone'),
            'email' => $verification->verifiedContact($user, 'email'),
        ];
        return response()->json($cases)->header('Cache-Control', 'private, no-store');
    }

    public function reviewQueue(Request $request)
    {
        $cases = MarketplaceVerification::query()
            ->when($request->filled('status'), fn ($query) => $query->where('status', $request->string('status')->toString()))
            ->with(['evidence:public_id,verification_id', 'property', 'lodging'])->latest('id')->paginate(20)
            ->through(function (MarketplaceVerification $case): array {
                $listing = $case->property ?? $case->lodging;

                return [
                    ...$this->summary($case),
                    'listing' => $listing ? [
                        'id' => $listing->public_id, 'title' => $listing->title,
                        'country' => $listing->country, 'city' => $listing->city, 'address' => $listing->address,
                        'latitude' => $listing->latitude, 'longitude' => $listing->longitude,
                    ] : null,
                    'possible_duplicates' => $listing instanceof Property ? $this->duplicateCandidates($listing) : [],
                ];
            });

        return response()->json($cases)->header('Cache-Control', 'private, no-store');
    }

    private function duplicateCandidates(Property $property): array
    {
        if (blank($property->address)) {
            return [];
        }

        return Property::query()->whereKeyNot($property->id)->where('country', $property->country)
            ->whereRaw('LOWER(TRIM(city)) = ?', [Str::lower(trim((string) $property->city))])
            ->whereRaw('LOWER(TRIM(address)) = ?', [Str::lower(trim((string) $property->address))])
            ->limit(10)->get(['public_id', 'title'])->toArray();
    }

    public function submit(Request $request, MarketplaceVerificationService $verification)
    {
        $data = $request->validate([
            'kind' => 'required|in:identity,property,lodging,organization,authorization',
            'subject' => 'required_unless:kind,identity|nullable|uuid',
            'employee_id' => 'required_if:kind,authorization|integer',
            'consent' => 'accepted',
            'notes' => 'nullable|string|max:1500',
            'documents' => 'required|array|min:1|max:4',
            'documents.*' => 'required|file|mimes:pdf,jpg,jpeg,png|max:5120',
        ]);

        $actor = $request->user();
        abort_if($actor->hasRole('broker') && $data['kind'] === 'authorization', 403);
        $attrs = ['submitted_by' => $actor->id, 'kind' => $data['kind'], 'notes' => $data['notes'] ?? null, 'consent_version' => 'v1'];
        if ($data['kind'] === 'identity') {
            $attrs['subject_fingerprint'] = $verification->identityFingerprint($actor);
        }
        if (in_array($data['kind'], ['property', 'lodging'], true)) {
            $listing = $data['kind'] === 'property'
                ? Property::where('public_id', $data['subject'])->where('owner_id', $actor->id)->firstOrFail()
                : Lodging::where('public_id', $data['subject'])->where('host_id', $actor->id)->firstOrFail();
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

        return response()->json(['data' => $this->summary($case)], 201)->header('Cache-Control', 'private, no-store');
    }

    public function decide(Request $request, string $id, MarketplaceVerificationService $verification)
    {
        $data = $request->validate([
            'status' => 'required|in:under_review,approved,rejected,suspended',
            'reason' => 'required_if:status,rejected,suspended|nullable|string|max:1000',
            'location_confirmed' => 'sometimes|boolean',
        ]);
        $case = DB::transaction(function () use ($id, $data, $request, $verification) {
            $case = MarketplaceVerification::where('public_id', $id)->lockForUpdate()->firstOrFail();
            $actor = $request->user();
            abort_if((int) $case->submitted_by === (int) $actor->id, 403, 'A separate reviewer is required.');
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
            $previous = $case->status;
            $previousReview = $case->reviewed_at;
            $case->update([
                'status' => $data['status'], 'reviewed_by' => $actor->id,
                'reviewed_at' => now(), 'decision_reason' => $data['reason'] ?? null,
            ]);
            if ($case->status === 'suspended' && $case->kind === 'ownership' && $case->property_id && $previousReview) {
                Property::whereKey($case->property_id)->where('verified_at', $previousReview)->update(['verified_at' => null]);
            }
            $this->audit($case, $actor->id, 'marketplace_verification_reviewed', $previous, $case->status);

            return $case->load('evidence');
        });

        return response()->json(['data' => $this->summary($case)]);
    }

    public function download(Request $request, string $id, string $evidence)
    {
        $case = MarketplaceVerification::where('public_id', $id)->firstOrFail();
        abort_if((int) $case->submitted_by === (int) $request->user()->id, 403);
        $document = $case->evidence()->where('public_id', $evidence)->firstOrFail();
        $contents = Storage::disk($document->disk)->get($document->path);
        abort_if($contents === null, 404);
        $plain = Crypt::decryptString($contents);
        $this->audit($case, $request->user()->id, 'marketplace_evidence_accessed');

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
        $channel = $request->validate(['channel' => 'required|in:phone,email'])['channel'];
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
        $data = $request->validate(['channel' => 'required|in:phone,email', 'code' => 'required|digits:6']);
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
        $valid = $channel === 'phone' ? preg_match('/^\+?[0-9]{7,15}$/D', $address) : filter_var($address, FILTER_VALIDATE_EMAIL);
        abort_unless($valid, 422, 'Add a valid contact to your profile first.');
        if (! app()->environment('local', 'testing')) {
            $driver = config('otp.driver');
            $available = $channel === 'phone' ? $driver === 'twilio'
                : $driver !== 'log' && $this->deliversMail(config('mail.default'));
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

    private function summary(MarketplaceVerification $case): array
    {
        return [
            'id' => $case->public_id, 'kind' => $case->kind, 'status' => $case->status,
            'submitted_by' => $case->submitted_by, 'property_id' => $case->property_id,
            'lodging_id' => $case->lodging_id, 'organization_id' => $case->organization_id,
            'member_id' => $case->member_id, 'notes' => $case->notes, 'decision_reason' => $case->decision_reason,
            'documents' => $case->evidence->pluck('public_id'), 'submitted_at' => $case->created_at,
            'reviewed_at' => $case->reviewed_at,
            'expires_at' => $case->status === 'approved' ? $case->reviewed_at?->copy()->addDays((int) config('marketplace.valid_days')) : null,
        ];
    }

    private function audit(MarketplaceVerification $case, int $actor, string $action, ?string $previous = null, ?string $next = null): void
    {
        ModerationLog::create([
            'moderatable_type' => MarketplaceVerification::class, 'moderatable_id' => $case->id,
            'moderatable_public_id' => $case->public_id, 'performed_by' => $actor,
            'action' => $action, 'previous_status' => $previous, 'new_status' => $next,
        ]);
    }
}
