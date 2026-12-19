<?php

namespace App\Actions\Moderation;

use App\Models\Lodging;
use App\Models\ModerationLog;
use App\Models\Property;
use App\Models\User;

/** Writes the moderation log entry for a staff decision on a listing. */
class RecordListingModerationAction
{
    public function __invoke(User $moderator, Property|Lodging $listing, string $action, ?string $previousStatus, string $newStatus, ?string $reason = null): void
    {
        ModerationLog::create([
            'moderatable_type' => $listing::class,
            'moderatable_id' => $listing->id,
            'moderatable_public_id' => $listing->public_id,
            'performed_by' => $moderator->id,
            'action' => $action,
            'previous_status' => $previousStatus,
            'new_status' => $newStatus,
            'reason' => $reason,
            'old_values' => ['status' => $previousStatus],
            'new_values' => ['status' => $newStatus],
        ]);
    }
}
