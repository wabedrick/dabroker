<?php

namespace App\Services;

use App\Notifications\AccountNotification;
use App\Models\Lodging;
use App\Models\ModerationDeletionRequest;
use App\Models\ModerationLog;
use App\Models\Property;
use App\Models\User;
use Illuminate\Support\Facades\DB;

class ModerationDeletionService
{
    private function model(string $kind): string
    {
        return match ($kind) {
            'user' => User::class,
            'property' => Property::class,
            'lodging' => Lodging::class,
            default => abort(422, 'Unsupported deletion target.'),
        };
    }

    private function checkTarget(User|Property|Lodging $target, User $actor): void
    {
        if ($target instanceof User) {
            abort_if($target->id === $actor->id, 403, 'You cannot request or approve your own account deletion.');
            abort_if($target->hasRole('super_admin'), 403, 'Super-admin accounts cannot be deleted here.');
            abort_if($target->hasRole('admin') && ! $actor->hasRole('super_admin'), 403, 'Only a super admin can manage administrator accounts.');
        }
    }

    public function request(User $actor, string $kind, string $key, string $reason): ModerationDeletionRequest
    {
        abort_unless($actor->hasAnyRole(['admin', 'super_admin']), 403);
        abort_unless($kind === 'user' ? ctype_digit($key) : \Illuminate\Support\Str::isUuid($key), 422, 'Use the account ID or listing UUID.');
        abort_if($kind === 'user' && ! $actor->can('admin.manage_users'), 403);

        return DB::transaction(function () use ($actor, $kind, $key, $reason) {
            $model = $this->model($kind);
            $target = $model::query()->where($kind === 'user' ? 'id' : 'public_id', $key)->lockForUpdate()->firstOrFail();
            $this->checkTarget($target, $actor);
            if ($pending = ModerationDeletionRequest::where('pending_key', $kind.':'.$target->id)->first()) {
                return $pending;
            }
            $case = ModerationDeletionRequest::create([
                'target_type' => $kind, 'target_id' => $target->id, 'target_key' => $key,
                'target_label' => $target instanceof User ? $target->name : $target->title,
                'requested_by' => $actor->id, 'reason' => $reason,
                'pending_key' => $kind.':'.$target->id, 'status' => 'pending',
            ]);
            $this->audit($case, $actor, 'deletion_requested');
            AccountNotification::staff(new AccountNotification(
                'moderation.deletion_requested', 'Deletion awaiting approval',
                "{$actor->name} asked to remove {$case->target_type} \"{$case->target_label}\".",
                AccountNotification::target('deletion_review', $case->public_id),
            ), ['super_admin'], $actor->id);

            return $case;
        }, 3);
    }

    public function decide(User $actor, string $id, string $decision, ?string $reason): ModerationDeletionRequest
    {
        abort_unless($actor->hasRole('super_admin'), 403, 'Only a super admin can decide deletion requests.');

        return DB::transaction(function () use ($actor, $id, $decision, $reason) {
            $case = ModerationDeletionRequest::where('public_id', $id)->lockForUpdate()->firstOrFail();
            abort_unless($case->status === 'pending', 409, 'This deletion request has already been decided.');
            if ($decision === 'approved') {
                $model = $this->model($case->target_type);
                $target = $model::withTrashed()->whereKey($case->target_id)->lockForUpdate()->firstOrFail();
                abort_if($target->trashed(), 409, 'The target was already deleted. Reject this stale request.');
                $this->checkTarget($target, $actor);
                if ($target instanceof User) {
                    // Retain references, bookings and payments while removing account access/publication.
                    $target->tokens()->delete();
                    DB::table('sessions')->where('user_id', $target->id)->delete();
                    $target->forceFill(['status' => 'banned', 'remember_token' => null])->save();
                    Property::where('owner_id', $target->id)->update(['status' => 'pending', 'is_available' => false]);
                    Lodging::where('host_id', $target->id)->update(['status' => 'pending', 'is_available' => false]);
                }
                $target->delete();
            }
            $case->update(['status' => $decision, 'reviewed_by' => $actor->id, 'reviewed_at' => now(),
                'decision_reason' => $reason, 'pending_key' => null]);
            $this->audit($case, $actor, 'deletion_'.$decision);
            AccountNotification::send(User::find($case->requested_by), new AccountNotification(
                'moderation.deletion_'.$decision, $decision === 'approved' ? 'Deletion approved' : 'Deletion not approved',
                $decision === 'approved'
                    ? "Your request to remove \"{$case->target_label}\" was approved."
                    : "Your request to remove \"{$case->target_label}\" was not approved: {$reason}",
                AccountNotification::target('deletion_review', $case->public_id),
            ));

            return $case;
        }, 3);
    }

    private function audit(ModerationDeletionRequest $case, User $actor, string $action): void
    {
        ModerationLog::create([
            'moderatable_type' => ModerationDeletionRequest::class, 'moderatable_id' => $case->id,
            'moderatable_public_id' => $case->public_id, 'performed_by' => $actor->id, 'action' => $action,
            'new_status' => $case->status, 'reason' => $case->decision_reason ?? $case->reason,
            'meta' => ['target_type' => $case->target_type, 'target_key' => $case->target_key],
        ]);
    }
}
