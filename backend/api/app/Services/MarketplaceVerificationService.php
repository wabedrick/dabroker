<?php

namespace App\Services;

use App\Models\Lodging;
use App\Models\MarketplaceVerification;
use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Models\User;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

class MarketplaceVerificationService
{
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

        return $case && $case->status === 'approved'
            && $case->reviewed_at
            && now()->lessThan($case->reviewed_at->copy()->addDays((int) config('marketplace.valid_days', 365)))
            ? $case : null;
    }

    public function verifiedContact(User $user, string $channel): bool
    {
        $address = $user->{$channel};
        $proof = $user->{"marketplace_{$channel}_proof"};

        return filled($address) && is_string($proof) && hash_equals($proof, $this->contactProof($address));
    }

    public function contactProof(string $address): string
    {
        return hash_hmac('sha256', $address, (string) config('app.key'));
    }

    public function identityFingerprint(User $user): string
    {
        return $this->contactProof(trim($user->name));
    }

    public function assertCanPublish(Property|Lodging $listing): ?MarketplaceVerification
    {
        if (! config('marketplace.enforce_verification')) {
            return null;
        }

        $managerId = $listing instanceof Property ? $listing->owner_id : $listing->host_id;
        $user = User::query()->findOrFail($managerId);
        $identity = MarketplaceVerification::query()->where('kind', 'identity')->where('submitted_by', $managerId)
            ->where('subject_fingerprint', $this->identityFingerprint($user));
        $requirements = [];

        if ($user->status !== 'active' || ! $this->verifiedContact($user, 'phone')
            || (filled($user->email) && ! $this->verifiedContact($user, 'email'))) {
            $requirements[] = 'Verify the listing manager’s phone number and email address, where supplied.';
        }
        if (! $this->eligible($identity)) {
            $requirements[] = 'Approve the listing manager’s identity evidence.';
        }

        if ($listing->property_organization_id) {
            $organization = PropertyOrganization::query()->findOrFail($listing->property_organization_id);
            if (! $this->organizationCanList($organization, $user)) {
                $requirements[] = 'Verify the organization and the listing manager’s authorization.';
            }
        }

        $ownership = $this->approvedCase($this->listingScope(MarketplaceVerification::query(), $listing)
            ->where('kind', 'ownership')->where('subject_fingerprint', $this->listingFingerprint($listing)));
        if (! $ownership) {
            $requirements[] = 'Approve ownership evidence and confirm the listing location.';
        }
        if ($requirements) {
            throw ValidationException::withMessages(['verification' => $requirements]);
        }

        return $ownership;
    }

    public function organizationCanList(PropertyOrganization $organization, User $user): bool
    {
        if (! $this->eligible(MarketplaceVerification::query()->where('kind', 'organization')->where('organization_id', $organization->id))) {
            return false;
        }
        if ((int) $organization->representative_id === (int) $user->id) {
            return true;
        }

        $member = $organization->members()->where('user_id', $user->id)->whereNull('revoked_at')->first();

        return $member && $this->eligible(MarketplaceVerification::query()->where('kind', 'authorization')->where('member_id', $member->id));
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
