<?php

namespace App\Actions\Lodging;

use App\Models\Lodging;
use App\Models\PropertyOrganization;
use App\Models\User;
use App\Notifications\AccountNotification;
use App\Services\ListingCreation;
use App\Services\MarketplaceVerificationService;

/**
 * A host lists a lodging for review. A retried request with the same
 * creation key returns the first lodging instead of making a second one.
 */
class CreateLodgingAction
{
    public function __construct(
        private readonly MarketplaceVerificationService $verification,
        private readonly ListingCreation $listingCreation,
    ) {}

    /** @param  array<string, mixed>  $fields  validated lodging fields */
    public function __invoke(User $host, array $fields, ?string $organizationPublicId, ?string $creationKey): Lodging
    {
        abort_if($host->hasLegacyListingRole(), 403, 'Complete the legacy account review before adding a lodging.');
        if ($organizationPublicId) {
            $organization = PropertyOrganization::where('public_id', $organizationPublicId)->firstOrFail();
            abort_unless($this->verification->organizationCanList($organization, $host), 403);
            $fields['property_organization_id'] = $organization->id;
        }
        $fields['host_id'] = $host->id;
        $fields['status'] = 'pending';

        return $this->listingCreation->once($host, Lodging::class, 'host_id', $creationKey,
            function (?string $key) use ($fields, $host): Lodging {
                $lodging = Lodging::create([...$fields, 'public_id' => $key]);
                // Runs only for a newly created listing, never for a retried request.
                AccountNotification::staff(new AccountNotification(
                    'listing.submitted', 'Lodging awaiting approval',
                    "{$host->name} listed \"{$lodging->title}\" for review.",
                    AccountNotification::target('lodging_review', $lodging->public_id),
                ), exceptUserId: $host->id);

                return $lodging;
            }, $fields['property_organization_id'] ?? null);
    }
}
