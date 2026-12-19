<?php

namespace App\Actions\Property;

use App\Actions\Moderation\RecordListingModerationAction;
use App\Enums\PropertyStatus;
use App\Models\Property;
use App\Models\User;
use App\Notifications\AccountNotification;

/** Staff reject a property and tell the owner why. */
class RejectPropertyAction
{
    public function __construct(private readonly RecordListingModerationAction $recordListingModerationAction) {}

    public function __invoke(User $moderator, Property $property, string $reason): Property
    {
        $previousStatus = $property->status;
        $property->forceFill([
            'status' => PropertyStatus::Rejected,
            'approved_at' => null,
            'approved_by' => $moderator->id,
            'rejection_reason' => $reason,
        ])->save();
        ($this->recordListingModerationAction)($moderator, $property, 'property_rejected', $previousStatus?->value, PropertyStatus::Rejected->value, $reason);

        AccountNotification::send($property->owner, new AccountNotification(
            'listing.rejected', 'Listing not approved',
            "Your property \"{$property->title}\" was not approved: {$reason}",
            AccountNotification::target('property', $property->public_id),
        ));

        return $property;
    }
}
