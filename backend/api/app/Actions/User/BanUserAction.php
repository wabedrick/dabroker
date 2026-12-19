<?php

namespace App\Actions\User;

use App\Models\User;

/** Bans an account and signs it out everywhere. */
class BanUserAction
{
    public function __construct(
        private readonly EnsureCanManageAccountAction $ensureCanManageAccountAction,
        private readonly RecordAccountModerationAction $recordAccountModerationAction,
    ) {}

    public function __invoke(User $administrator, User $account): User
    {
        ($this->ensureCanManageAccountAction)($administrator, $account);
        abort_if($account->id === $administrator->id, 403, 'You cannot ban your own account.');

        $previousStatus = $account->status;
        $account->update(['status' => 'banned']);
        $account->tokens()->delete();
        ($this->recordAccountModerationAction)($administrator, $account, 'user_banned', ['status' => $previousStatus], ['status' => 'banned']);

        return $account;
    }
}
