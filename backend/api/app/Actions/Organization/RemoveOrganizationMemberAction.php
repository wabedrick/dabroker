<?php

namespace App\Actions\Organization;

use App\Models\PropertyOrganization;
use App\Models\User;
use App\Notifications\AccountNotification;

/** Removes a staff member, or withdraws an invitation not yet answered. */
class RemoveOrganizationMemberAction
{
    public function __invoke(PropertyOrganization $organization, int $userId): void
    {
        $member = $organization->members()->where('user_id', $userId)->whereNull('revoked_at')->first();
        if (! $member) {
            return;
        }
        $member->update(['revoked_at' => now()]);

        $target = AccountNotification::target('organization', $organization->public_id);
        AccountNotification::send(User::find($userId), $member->accepted_at
            ? new AccountNotification(
                'organization.member_removed', 'Organization access removed',
                "Your staff access to {$organization->legal_name} was removed.", $target,
            )
            : new AccountNotification(
                'organization.invitation_withdrawn', 'Invitation withdrawn',
                "{$organization->legal_name} withdrew its staff invitation.", $target,
            ));
    }
}
