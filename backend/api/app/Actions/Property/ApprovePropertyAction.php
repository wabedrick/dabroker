<?php

namespace App\Actions\Property;

use App\Actions\Moderation\RecordListingModerationAction;
use App\Enums\PropertyStatus;
use App\Models\Property;
use App\Models\User;
use App\Notifications\AccountNotification;
use App\Services\MarketplaceVerificationService;
use App\Services\OwnerListingLimit;
use Illuminate\Support\Facades\DB;

/** Staff publish a property that meets the listing limit and verification rules. */
class ApprovePropertyAction
{
    public function __construct(
        private readonly MarketplaceVerificationService $verification,
        private readonly OwnerListingLimit $listingLimit,
        private readonly RecordListingModerationAction $recordListingModerationAction,
    ) {}

    public function __invoke(User $moderator, Property $property): Property
    {
        $property = DB::transaction(function () use ($moderator, $property): Property {
            $property = Property::query()->lockForUpdate()->findOrFail($property->id);
            $this->listingLimit->assertCanPublish($property, $property->status === PropertyStatus::Approved);
            $ownership = $this->verification->assertCanPublish($property);

            $previousStatus = $property->status;
            $property->forceFill([
                'status' => PropertyStatus::Approved,
                'approved_at' => now(),
                'verified_at' => $ownership?->reviewed_at ?? $property->verified_at,
                'approved_by' => $moderator->id,
                'rejection_reason' => null,
                'published_at' => $property->published_at ?? now(),
            ])->save();
            ($this->recordListingModerationAction)($moderator, $property, 'property_approved', $previousStatus?->value, PropertyStatus::Approved->value);

            return $property;
        }, 3);

        AccountNotification::send($property->owner, new AccountNotification(
            'listing.approved', 'Listing approved', "Your property \"{$property->title}\" is approved and visible to buyers.",
            AccountNotification::target('property', $property->public_id),
        ));

        return $property;
    }
}
