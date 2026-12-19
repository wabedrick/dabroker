<?php

namespace App\Actions\User;

use App\Models\User;
use Illuminate\Support\Facades\DB;

/** A super admin gives an active, email-verified account the admin role. */
class PromoteToAdministratorAction
{
    public function __construct(private readonly RecordAccountModerationAction $recordAccountModerationAction) {}

    public function __invoke(User $superAdmin, User $account): void
    {
        abort_unless($superAdmin->hasRole('super_admin'), 403, 'Only a super admin can promote administrators.');

        DB::transaction(function () use ($superAdmin, $account): void {
            $target = User::whereKey($account->id)->lockForUpdate()->firstOrFail();
            abort_unless($target->status === 'active' && $target->email_verified_at, 409, 'Activate and email-verify the account before promotion.');
            abort_if($target->hasRole('super_admin'), 409, 'This account is already a super admin.');
            if ($target->hasRole('admin')) {
                return;
            }
            $before = $target->getRoleNames()->all();
            $target->assignRole('admin');
            ($this->recordAccountModerationAction)($superAdmin, $target, 'user_promoted_to_admin', ['roles' => $before], ['roles' => $target->getRoleNames()->all()]);
        }, 3);
    }
}
