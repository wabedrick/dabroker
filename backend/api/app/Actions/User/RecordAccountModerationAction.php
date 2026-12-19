<?php

namespace App\Actions\User;

use App\Models\ModerationLog;
use App\Models\User;

/** Writes the moderation log entry for an administrator's change to an account. */
class RecordAccountModerationAction
{
    /**
     * @param  array<string, mixed>  $oldValues
     * @param  array<string, mixed>  $newValues
     */
    public function __invoke(User $administrator, User $account, string $action, array $oldValues, array $newValues, ?string $reason = null): void
    {
        ModerationLog::create([
            'moderatable_type' => User::class,
            'moderatable_id' => $account->id,
            'moderatable_public_id' => (string) $account->id,
            'performed_by' => $administrator->id,
            'action' => $action,
            'previous_status' => $oldValues['status'] ?? null,
            'new_status' => $newValues['status'] ?? null,
            'reason' => $reason,
            'old_values' => $oldValues,
            'new_values' => $newValues,
        ]);
    }
}
