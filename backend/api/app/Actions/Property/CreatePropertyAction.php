<?php

namespace App\Actions\Property;

use App\Enums\PropertyStatus;
use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Models\User;
use App\Notifications\AccountNotification;
use App\Services\ListingCreation;
use App\Services\MarketplaceVerificationService;
use App\Services\PropertyPublication;
use Illuminate\Support\Facades\DB;

/**
 * An owner lists a property. A verified owner's listing publishes at once;
 * anyone else's waits for staff, who are told. A retried request with the
 * same creation key returns the first property instead of making another.
 */
class CreatePropertyAction
{
    public function __construct(
        private readonly MarketplaceVerificationService $verification,
        private readonly PropertyPublication $publication,
        private readonly ListingCreation $listingCreation,
    ) {}

    /** @param  array<string, mixed>  $fields  validated by StorePropertyRequest */
    public function __invoke(User $owner, array $fields, ?string $organizationPublicId, ?string $creationKey): Property
    {
        if ($organizationPublicId) {
            $organization = PropertyOrganization::where('public_id', $organizationPublicId)->firstOrFail();
            abort_unless($this->verification->organizationCanList($organization, $owner), 403);
            $fields['property_organization_id'] = $organization->id;
        }

        return $this->listingCreation->once($owner, Property::class, 'owner_id', $creationKey,
            fn (?string $key) => DB::transaction(function () use ($owner, $fields, $key): Property {
                $property = $owner->properties()->create([
                    'public_id' => $key,
                    ...$fields, 'status' => PropertyStatus::Pending, 'approved_by' => null,
                    'approved_at' => null, 'rejection_reason' => null,
                ]);
                $this->publication->approvePending($property);
                $property = $property->fresh('owner');
                // Runs only for a newly created listing, never for a retried request.
                if ($property->status === PropertyStatus::Pending) {
                    AccountNotification::staff(new AccountNotification(
                        'listing.submitted', 'Property awaiting approval',
                        "{$property->owner?->name} listed \"{$property->title}\" for review.",
                        AccountNotification::target('property_review', $property->public_id),
                    ), exceptUserId: $property->owner_id);
                }

                return $property;
            }, 3), $fields['property_organization_id'] ?? null);
    }
}
