<?php

namespace App\Services;

use App\Models\Lodging;
use App\Models\MarketplaceEvidenceRequirement;
use App\Models\MarketplaceVerification;
use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Models\User;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class MarketplaceVerificationService
{
    public function ownershipRequirements(Property|Lodging $listing): array
    {
        $country = trim((string) $listing->country);
        $market = DB::table('marketplace_countries')
            ->where(fn ($query) => $query->where('code', strtoupper($country))->orWhereRaw('LOWER(name) = ?', [mb_strtolower($country)]))
            ->value('code');
        $kind = $listing instanceof Property ? 'property' : 'lodging';
        $type = mb_strtolower(trim((string) $listing->type));
        $rules = MarketplaceEvidenceRequirement::where('country_code', $market)->where('kind', $kind)
            ->whereIn('listing_type', [$type, '*'])->get()->keyBy('listing_type');
        $rule = $rules->get($type) ?? $rules->get('*');

        return [
            'minimum_documents' => $rule?->minimum_documents ?? 1,
            'maximum_documents' => 4,
            'accepted_evidence' => $rule?->accepted_evidence ?? [],
            'instructions' => $rule?->instructions ?? 'Provide evidence of ownership and the location of this listing.',
        ];
    }

    public function listingScope(Builder $query, Property|Lodging $listing): Builder
    {
        $key = $listing instanceof Property ? 'property_id' : 'lodging_id';

        return $query->where($key, $listing->id);
    }

    public function listingFingerprint(Property|Lodging $listing): string
    {
        return hash('sha256', json_encode([
            $listing->country, $listing->city, $listing->address,
            $listing->latitude === null ? null : round((float) $listing->latitude, 6),
            $listing->longitude === null ? null : round((float) $listing->longitude, 6),
            $listing->property_organization_id,
        ], JSON_THROW_ON_ERROR));
    }

    public function eligible(Builder $cases): bool
    {
        return $this->approvedCase($cases) !== null;
    }

    private function approvedCase(Builder $cases): ?MarketplaceVerification
    {
        $case = $cases->latest('id')->first();

        return $this->currentApproval($case) ? $case : null;
    }

    private function currentApproval(?MarketplaceVerification $case): bool
    {
        return $case && $case->status === 'approved' && $case->reviewed_at
            && now()->lessThan($case->reviewed_at->copy()->addDays((int) config('marketplace.valid_days', 365)));
    }

    public function ownershipReviewDate(Property|Lodging $listing): ?\Illuminate\Support\Carbon
    {
        $listing->loadMissing('ownershipReview');
        $case = $listing->ownershipReview;

        return $this->currentApproval($case) && $case->subject_fingerprint === $this->listingFingerprint($listing)
            ? $case->reviewed_at : null;
    }

    public function publicIdentityChecks(Property|Lodging $listing): array
    {
        $manager = $listing instanceof Property ? $listing->owner : $listing->host;
        // Only lodgings read this case; properties use the owner approval below.
        $identity = $listing instanceof Lodging && $manager ? $this->approvedCase(MarketplaceVerification::where('kind', 'identity')
            ->where('submitted_by', $manager->id)) : null;

        return [
            'identity_verified' => $listing instanceof Property
                ? ($manager && $this->propertyOwnerApproval($manager) !== null)
                : ($identity !== null && $identity->subject_fingerprint === $this->identityFingerprint($manager)),
            'physically_inspected' => $this->ownershipReviewDate($listing) !== null
                && $listing->ownershipReview->inspection_document !== null
                && $listing->ownershipReview->inspected_on?->copy()->addDays((int) config('marketplace.valid_days', 365))->isFuture(),
            'organization_verified' => $listing->property_organization_id !== null
                && $this->eligible(MarketplaceVerification::where('kind', 'organization')->where('organization_id', $listing->property_organization_id)),
        ];
    }

    public function verifiedContact(User $user, string $channel): bool
    {
        // Phone proofs are historical only. Email verification follows the current address.
        return $channel === 'email' && filled($user->email) && $user->email_verified_at !== null;
    }

    public function contactProof(string $address): string
    {
        return hash_hmac('sha256', $address, (string) config('app.key'));
    }

    public function identityFingerprint(User $user): string
    {
        return $this->contactProof(trim($user->name));
    }

    /** Property owner verification is reusable and does not expire with listing evidence. */
    public function propertyOwnerApproval(User $user): ?MarketplaceVerification
    {
        $user = $this->withAccountColumns($user);

        return $user->hasLegacyListingRole() ? null : $this->identityApproval($user);
    }

    /** The person's identity, as staff approved it under the name they use now. */
    public function identityApproval(User $user): ?MarketplaceVerification
    {
        $user = $this->withAccountColumns($user);
        if ($user->status !== 'active' || ! $this->verifiedContact($user, 'email')) {
            return null;
        }
        $case = $user->relationLoaded('latestOwnerIdentity') ? $user->getRelation('latestOwnerIdentity')
            : MarketplaceVerification::where('kind', 'identity')->where('submitted_by', $user->id)->latest('id')->first();

        return $case && $case->status === 'approved' && $case->reviewed_at
            && $case->subject_fingerprint === $this->identityFingerprint($user) ? $case : null;
    }

    /** Public listing queries intentionally select only public owner columns. */
    private function withAccountColumns(User $user): User
    {
        return array_diff(['status', 'email', 'email_verified_at'], array_keys($user->getAttributes())) ? $user->fresh() : $user;
    }

    public function requiresVerification(Property|Lodging $listing, ?User $manager = null): bool
    {
        if ($listing instanceof Property) {
            return true;
        }
        if (config('marketplace.enforce_verification') || $listing->property_organization_id) {
            return true;
        }
        $manager ??= User::findOrFail($listing instanceof Property ? $listing->owner_id : $listing->host_id);

        return $manager->legacy_listing_manager || $manager->hasLegacyListingRole();
    }

    public function assertCanPublish(Property|Lodging $listing): ?MarketplaceVerification
    {
        $managerId = $listing instanceof Property ? $listing->owner_id : $listing->host_id;
        $user = User::query()->findOrFail($managerId);
        if ($user->hasLegacyListingRole()) {
            throw ValidationException::withMessages(['verification' => 'An administrator must review and transition this legacy account before publication.']);
        }
        if (! $this->requiresVerification($listing, $user)) {
            return null;
        }
        $identity = $this->approvedCase(MarketplaceVerification::where('kind', 'identity')->where('submitted_by', $managerId));
        $requirements = [];

        if ($user->status !== 'active' || ! $this->verifiedContact($user, 'email')) {
            $requirements[] = 'Verify the listing manager’s email address.';
        }
        if ($listing instanceof Property ? $this->propertyOwnerApproval($user) === null
            : (! $identity || $identity->subject_fingerprint !== $this->identityFingerprint($user))) {
            $requirements[] = 'Approve the listing manager’s identity evidence.';
        }

        if ($listing->property_organization_id) {
            $organization = PropertyOrganization::query()->findOrFail($listing->property_organization_id);
            if (! $this->organizationCanList($organization, $user)) {
                $requirements[] = 'Verify the organization and the listing manager’s authorization.';
            }
        }

        $ownership = $this->approvedCase($this->listingScope(MarketplaceVerification::query(), $listing)->where('kind', 'ownership'));
        if ($listing instanceof Lodging && (! $ownership || $ownership->subject_fingerprint !== $this->listingFingerprint($listing))) {
            $requirements[] = 'Approve ownership evidence and confirm the listing location.';
        }
        if ($requirements) {
            throw ValidationException::withMessages(['verification' => $requirements]);
        }

        return $ownership && $ownership->subject_fingerprint === $this->listingFingerprint($listing) ? $ownership : null;
    }

    public function organizationCanList(PropertyOrganization $organization, User $user): bool
    {
        return PropertyOrganization::whereKey($organization->id)->authorizedFor($user->id)->exists();
    }

    public function publicOrganization(Property|Lodging $listing): ?array
    {
        if (! $listing->property_organization_id) {
            return null;
        }
        $organization = $listing->relationLoaded('propertyOrganization')
            ? $listing->propertyOrganization
            : $listing->propertyOrganization()->first();

        return $organization ? ['id' => $organization->public_id, 'legal_name' => $organization->legal_name] : null;
    }
}
