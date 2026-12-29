<?php

namespace App\Services;

use App\Models\User;
use App\Models\UserBlock;
use Illuminate\Contracts\Database\Query\Builder;

/**
 * Who may not reach whom: people who blocked each other, and suspended accounts.
 * A block works both ways, so neither person can use it to reach the other.
 */
class UserBlocks
{
    public function between(?int $first, ?int $second): bool
    {
        if (! $first || ! $second || $first === $second) {
            return false;
        }

        return UserBlock::query()
            ->where(fn ($pair) => $pair->where('blocker_id', $first)->where('blocked_id', $second))
            ->orWhere(fn ($pair) => $pair->where('blocker_id', $second)->where('blocked_id', $first))
            ->exists();
    }

    /** The message does not say who blocked whom. */
    public function assertCanInteract(?int $first, ?int $second): void
    {
        abort_if($this->between($first, $second), 403, 'You and this person cannot contact each other on DaBroker.');
        abort_if($this->suspended($second), 403, 'This person is not available on DaBroker.');
    }

    public function suspended(?int $userId): bool
    {
        return $userId !== null && User::withTrashed()->whereKey($userId)->where('status', 'banned')->exists();
    }

    /**
     * Leaves out what suspended accounts posted, and what the viewer should not
     * see because of a block in either direction.
     *
     * @param  Builder  $query
     */
    public function hideFrom(?User $viewer, $query, string $ownerColumn): void
    {
        $query->whereNotIn($ownerColumn, User::withTrashed()->where('status', 'banned')->select('id'));
        if (! $viewer) {
            return;
        }
        $query->whereNotIn($ownerColumn, UserBlock::query()->where('blocker_id', $viewer->id)->select('blocked_id'))
            ->whereNotIn($ownerColumn, UserBlock::query()->where('blocked_id', $viewer->id)->select('blocker_id'));
    }
}
