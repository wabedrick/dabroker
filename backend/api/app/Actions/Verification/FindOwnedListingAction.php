<?php

namespace App\Actions\Verification;

use App\Models\Lodging;
use App\Models\Property;
use App\Models\User;
use App\Services\MarketplaceVerificationService;

/** Finds a listing the account owns, or one its organization lets it manage. */
class FindOwnedListingAction
{
    public function __construct(private readonly MarketplaceVerificationService $verification) {}

    /** @param  'property'|'lodging'  $kind */
    public function __invoke(string $kind, string $publicId, User $owner): Property|Lodging
    {
        $listing = $kind === 'property'
            ? Property::where('public_id', $publicId)->where('owner_id', $owner->id)->firstOrFail()
            : Lodging::where('public_id', $publicId)->where('host_id', $owner->id)->firstOrFail();
        if ($listing->property_organization_id) {
            abort_unless($this->verification->organizationCanList($listing->propertyOrganization, $owner), 403);
        }

        return $listing;
    }
}
