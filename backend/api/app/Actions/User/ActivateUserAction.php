<?php

namespace App\Actions\User;

use App\Models\User;

/** Reactivates an account. */
class ActivateUserAction
{
    public function __construct(
        private readonly EnsureCanManageAccountAction $ensureCanManageAccountAction,
        private readonly RecordAccountModerationAction $recordAccountModerationAction,
    ) {}

    public function __invoke(User $administrator, User $account): User
    {
        ($this->ensureCanManageAccountAction)($administrator, $account);

        $previousStatus = $account->status;
        $account->update(['status' => 'active']);
        ($this->recordAccountModerationAction)($administrator, $account, 'user_activated', ['status' => $previousStatus], ['status' => 'active']);

        return $account;
    }
}
