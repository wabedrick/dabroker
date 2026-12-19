<?php

namespace App\Actions\User;

use App\Models\ModerationLog;
use App\Models\User;
use App\Services\SecurityMonitor;
use Illuminate\Support\Facades\DB;

/**
 * Writes the moderation log entry for an administrator's change to an account,
 * and records role and status changes as security events once they commit.
 * Granting an admin role always alerts every super admin.
 */
class RecordAccountModerationAction
{
    private const PRIVILEGED_ROLES = ['admin', 'super_admin'];

    public function __construct(private readonly SecurityMonitor $securityMonitor) {}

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

        $this->recordSecurityEvents($administrator, $account, $oldValues, $newValues);
    }

    /**
     * @param  array<string, mixed>  $oldValues
     * @param  array<string, mixed>  $newValues
     */
    private function recordSecurityEvents(User $administrator, User $account, array $oldValues, array $newValues): void
    {
        $context = ['account_id' => $account->id, 'performed_by' => $administrator->id];
        $before = array_intersect((array) ($oldValues['roles'] ?? []), self::PRIVILEGED_ROLES);
        $after = array_intersect((array) ($newValues['roles'] ?? []), self::PRIVILEGED_ROLES);
        $granted = array_values(array_diff($after, $before));
        $removed = array_key_exists('roles', $newValues) ? array_values(array_diff($before, $after)) : [];
        $statusChanged = array_key_exists('status', $newValues) && ($oldValues['status'] ?? null) !== $newValues['status'];
        if (! $granted && ! $removed && ! $statusChanged) {
            return;
        }
        $name = $account->name;
        $actor = $administrator->name;

        DB::afterCommit(function () use ($context, $granted, $removed, $statusChanged, $oldValues, $newValues, $name, $actor): void {
            if ($granted) {
                $this->securityMonitor->record('admin.privilege_granted', $context + ['roles' => $granted]);
                $this->securityMonitor->alert('Security alert: admin role granted',
                    "{$actor} gave {$name} (account {$context['account_id']}) the ".implode(' and ', $granted).' role. If this was not expected, remove it and change the password of the account that did it.');
            }
            if ($removed) {
                $this->securityMonitor->record('admin.privilege_removed', $context + ['roles' => $removed]);
            }
            if ($statusChanged) {
                $this->securityMonitor->record('admin.account_status_changed', $context + [
                    'from' => $oldValues['status'] ?? null, 'to' => $newValues['status'],
                ]);
            }
        });
    }
}
