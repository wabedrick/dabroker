<?php

namespace App\Actions\Property;

use App\Actions\Moderation\FlagReviewedListingEditAction;
use App\Enums\PropertyStatus;
use App\Models\Property;
use App\Models\User;
use App\Notifications\AccountNotification;
use App\Services\MarketplaceVerificationService;
use App\Services\OwnerListingLimit;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Gate;

/**
 * An owner edits a property. An unverified owner's published property that
 * moves is hidden until staff approve it again, and publishing respects the
 * owner's listing limit and verification. Staff hear about other notable edits
 * to a property they approved.
 */
class UpdatePropertyAction
{
    private const LOCATION_FIELDS = ['country', 'city', 'address', 'latitude', 'longitude'];

    public function __construct(
        private readonly MarketplaceVerificationService $verification,
        private readonly OwnerListingLimit $listingLimit,
        private readonly FlagReviewedListingEditAction $flagReviewedListingEdit,
    ) {}

    /** @param  array<string, mixed>  $changes  validated by UpdatePropertyRequest */
    public function __invoke(User $editor, Property $property, array $changes): Property
    {
        // Pausing or reopening alone is a narrower permission than editing.
        $ability = array_keys($changes) === ['is_available'] ? 'updateAvailability' : 'update';

        return DB::transaction(function () use ($editor, $property, $changes, $ability): Property {
            $current = Property::whereKey($property->id)->lockForUpdate()->firstOrFail();
            Gate::forUser($editor)->authorize($ability, $current);
            $wasActive = $current->status === PropertyStatus::Approved && $current->is_available;
            $current->fill($changes);
            if ($current->status === PropertyStatus::Approved && $current->isDirty(self::LOCATION_FIELDS)
                && $this->verification->requiresVerification($current) && ! $this->verification->propertyOwnerApproval($current->owner)) {
                $current->forceFill([
                    'status' => PropertyStatus::Pending,
                    'verified_at' => null,
                    'approved_at' => null,
                    'approved_by' => null,
                ]);
                AccountNotification::staff(new AccountNotification(
                    'listing.resubmitted', 'Property needs re-approval',
                    "The location of \"{$current->title}\" changed. It is hidden until it is approved again.",
                    AccountNotification::target('property_review', $current->public_id),
                ), exceptUserId: (int) $editor->id);
            }
            if ($current->status === PropertyStatus::Approved) {
                $this->listingLimit->assertCanPublish($current, $wasActive && ! $current->isDirty('country'));
                if (! $wasActive && $current->is_available) {
                    $this->verification->assertCanPublish($current);
                }
            }
            $this->flagReviewedListingEdit->forChanges($current, $editor);
            $current->save();

            return $current;
        }, 3);
    }
}
