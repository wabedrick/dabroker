<?php

namespace App\Actions\User;

use App\Models\User;

/** Only a super admin may manage another administrator's account. */
class EnsureCanManageAccountAction
{
    public function __invoke(User $administrator, User $account): void
    {
        abort_if(
            $account->hasAnyRole(['admin', 'super_admin']) && ! $administrator->hasRole('super_admin'),
            403,
            'You do not have permission to manage this account.',
        );
    }
}
