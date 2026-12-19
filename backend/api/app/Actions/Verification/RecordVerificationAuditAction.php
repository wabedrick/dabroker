<?php

namespace App\Actions\Verification;

use App\Models\MarketplaceVerification;
use App\Models\ModerationLog;

/** Writes the moderation log entry for an action taken on a verification case. */
class RecordVerificationAuditAction
{
    /** @param  array<string, mixed>  $meta */
    public function __invoke(
        MarketplaceVerification $case,
        int $actorId,
        string $action,
        ?string $previousStatus = null,
        ?string $newStatus = null,
        array $meta = [],
    ): void {
        ModerationLog::create([
            'moderatable_type' => MarketplaceVerification::class, 'moderatable_id' => $case->id,
            'moderatable_public_id' => $case->public_id, 'performed_by' => $actorId,
            'action' => $action, 'previous_status' => $previousStatus, 'new_status' => $newStatus,
            'meta' => $meta,
        ]);
    }
}
