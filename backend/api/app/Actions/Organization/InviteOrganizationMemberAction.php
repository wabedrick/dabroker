<?php

namespace App\Actions\Organization;

use App\Models\MarketplaceVerification;
use App\Models\PropertyOrganization;
use App\Models\User;
use App\Notifications\AccountNotification;
use App\Services\MarketplaceEntitlements;
use Illuminate\Support\Facades\DB;

/**
 * Invites an account to an organization's staff. They get staff access only
 * after accepting, so nobody can be made staff of an organization unasked.
 */
class InviteOrganizationMemberAction
{
    public function __construct(private readonly MarketplaceEntitlements $entitlements) {}

    public function __invoke(User $representative, PropertyOrganization $organization, int $userId): void
    {
        abort_if((int) $representative->id === $userId, 422);

        DB::transaction(function () use ($organization, $userId): void {
            PropertyOrganization::whereKey($organization->id)->lockForUpdate()->firstOrFail();
            $current = $organization->members()->where('user_id', $userId)->first();
            if ($current && ! $current->revoked_at) {
                return;
            }
            $limit = $this->entitlements->organizationStaffLimit($organization->id);
            // Open invitations hold a seat, so accepting can never exceed the limit.
            abort_if($limit !== null && $organization->members()->whereNull('revoked_at')->count() >= $limit, 422, 'The organization has reached its plan staff limit. Existing staff records are preserved.');
            $member = $organization->members()->firstOrCreate(['user_id' => $userId], ['accepted_at' => null]);
            if ($member->revoked_at) {
                // A returning member starts over: earlier staff authorizations no longer count.
                MarketplaceVerification::where('member_id', $member->id)
                    ->whereIn('status', ['pending', 'under_review', 'approved'])->update(['status' => 'suspended']);
                $member->update(['revoked_at' => null, 'accepted_at' => null]);
            }
            AccountNotification::send(User::find($userId), new AccountNotification(
                'organization.member_invited', 'Invitation to join an organization',
                "{$organization->legal_name} invited you to join as staff. Open Organizations to accept or decline.",
                AccountNotification::target('organization', $organization->public_id),
            ));
        });
    }
}
