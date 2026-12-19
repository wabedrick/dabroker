<?php

namespace App\Actions\Organization;

use App\Models\PropertyOrganization;
use App\Models\User;
use App\Notifications\AccountNotification;
use Illuminate\Support\Facades\DB;

/** The invited account accepts or declines, and the representative is told. */
class AnswerOrganizationInvitationAction
{
    public function __invoke(User $invitee, string $organizationPublicId, bool $accept): void
    {
        DB::transaction(function () use ($invitee, $organizationPublicId, $accept): void {
            $organization = PropertyOrganization::where('public_id', $organizationPublicId)->lockForUpdate()->firstOrFail();
            $member = $organization->members()->pending()->where('user_id', $invitee->id)->firstOrFail();
            $member->update($accept ? ['accepted_at' => now()] : ['revoked_at' => now()]);

            $target = AccountNotification::target('organization', $organization->public_id);
            AccountNotification::send(User::find($organization->representative_id), $accept
                ? new AccountNotification(
                    'organization.invitation_accepted', 'Staff invitation accepted',
                    "{$invitee->name} accepted your invitation to join {$organization->legal_name}.", $target,
                )
                : new AccountNotification(
                    'organization.invitation_declined', 'Staff invitation declined',
                    "{$invitee->name} declined your invitation to join {$organization->legal_name}.", $target,
                ));
        });
    }
}
