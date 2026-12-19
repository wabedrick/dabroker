<?php

namespace App\Actions\Lodging;

use App\Actions\Moderation\RecordListingModerationAction;
use App\Models\Lodging;
use App\Models\User;
use App\Notifications\AccountNotification;

/** Staff reject a lodging and tell the host why. */
class RejectLodgingAction
{
    public function __construct(private readonly RecordListingModerationAction $recordListingModerationAction) {}

    public function __invoke(User $moderator, Lodging $lodging, string $reason): Lodging
    {
        $previousStatus = $lodging->status;
        $lodging->forceFill([
            'status' => 'rejected',
            'approved_at' => null,
            'approved_by' => $moderator->id,
            'rejection_reason' => $reason,
        ])->save();
        ($this->recordListingModerationAction)($moderator, $lodging, 'lodging_rejected', $previousStatus, 'rejected', $reason);

        AccountNotification::send($lodging->host, new AccountNotification(
            'listing.rejected', 'Lodging not approved', "Your lodging \"{$lodging->title}\" was not approved: {$reason}",
            AccountNotification::target('lodging', $lodging->public_id),
        ));

        return $lodging;
    }
}
