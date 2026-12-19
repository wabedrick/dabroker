<?php

namespace App\Actions\Verification;

use App\Models\MarketplaceVerification;
use App\Models\PropertyOrganization;
use App\Models\PropertyOrganizationMember;
use App\Models\User;

/** Stops anyone reviewing evidence they, or their organization, submitted. */
class EnsureIndependentReviewerAction
{
    public function __invoke(MarketplaceVerification $case, User $reviewer): void
    {
        abort_if((int) $case->submitted_by === (int) $reviewer->id, 403, 'A separate reviewer is required.');
        if ($case->member_id) {
            abort_if(PropertyOrganizationMember::whereKey($case->member_id)->where('user_id', $reviewer->id)->exists(),
                403, 'A separate reviewer is required for employee authorization.');
        }
        $organizationId = $case->organization_id ?? $case->property?->property_organization_id
            ?? $case->lodging?->property_organization_id;
        if ($organizationId) {
            $affiliated = PropertyOrganization::whereKey($organizationId)->where(function ($query) use ($reviewer) {
                $query->where('representative_id', $reviewer->id)
                    ->orWhereHas('members', fn ($members) => $members->where('user_id', $reviewer->id)->whereNull('revoked_at'));
            })->exists();
            abort_if($affiliated, 403, 'An independent reviewer outside the organization is required.');
        }
    }
}
