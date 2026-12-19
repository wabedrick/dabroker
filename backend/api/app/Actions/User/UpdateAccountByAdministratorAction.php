<?php

namespace App\Actions\User;

use App\Models\User;
use Illuminate\Support\Arr;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

/**
 * An administrator edits an account's profile, status and roles. Admin roles
 * stay with super admins, nobody can lock themselves out, and the closed
 * broker roles cannot be handed out again.
 */
class UpdateAccountByAdministratorAction
{
    private const RESTRICTED_ROLES = ['admin', 'super_admin'];

    private const MARKETPLACE_ROLES = ['seller', 'host', 'professional', 'buyer'];

    private User $administrator;

    public function __construct(
        private readonly EnsureCanManageAccountAction $ensureCanManageAccountAction,
        private readonly RecordAccountModerationAction $recordAccountModerationAction,
    ) {}

    /** @param  array<string, mixed>  $changes  validated by UpdateUserRequest; absent keys are left alone */
    public function __invoke(User $administrator, User $account, array $changes): void
    {
        $this->administrator = $administrator;

        DB::transaction(function () use ($account, $changes): void {
            $this->apply(User::whereKey($account->id)->lockForUpdate()->firstOrFail(), $changes);
        }, 3);
    }

    /** @param  array<string, mixed>  $changes */
    private function apply(User $account, array $changes): void
    {
        $originalStatus = $account->status;
        $originalPreference = $account->preferred_role;
        $originalRoles = $account->getRoleNames()->values()->all();

        $this->guard($account, $changes, $originalRoles);
        $changes = $this->withRoleTransition($account, $changes);
        if (array_key_exists('roles', $changes)) {
            $changes['roles'] = $this->withBuyerRole($changes['roles']);
            $this->guardRoleChange($account, $changes['roles'], $originalRoles);
        }

        if ($account->hasLegacyListingRole()) {
            $account->forceFill(['legacy_listing_manager' => true]);
        }
        $account->fill(Arr::only($changes, ['name', 'email', 'phone', 'country_code', 'bio', 'status', 'preferred_role', 'metadata']));
        if ($account->isDirty()) {
            $account->save();
        }
        if ($account->status !== $originalStatus && $account->status !== 'active') {
            $account->tokens()->delete();
        }
        if (array_key_exists('roles', $changes)) {
            $account->syncRoles($changes['roles']);
        }

        $this->recordChanges($account, $changes, $originalStatus, $originalRoles, $originalPreference);
    }

    /**
     * @param  array<string, mixed>  $changes
     * @param  list<string>  $originalRoles
     */
    private function guard(User $account, array $changes, array $originalRoles): void
    {
        ($this->ensureCanManageAccountAction)($this->administrator, $account);

        if ($account->id === $this->administrator->id) {
            abort_if(isset($changes['status']) && $changes['status'] !== 'active', 403, 'You cannot disable your own administrator account.');
            abort_if(isset($changes['roles']) && $account->hasRole('super_admin') && ! in_array('super_admin', $changes['roles'], true), 403, 'You cannot remove your own super-admin role.');
        }

        $newLegacyRoles = array_intersect(array_diff($changes['roles'] ?? [], $originalRoles), User::LEGACY_BROKER_ROLES);
        if ($newLegacyRoles || (isset($changes['preferred_role']) && $changes['preferred_role'] !== $account->preferred_role
            && in_array($changes['preferred_role'], User::LEGACY_BROKER_ROLES, true))) {
            throw ValidationException::withMessages(['roles' => 'New broker assignments are closed.']);
        }
    }

    /**
     * Moving a former broker off the broker role also moves their preferred
     * role to one of the marketplace roles they keep.
     *
     * @param  array<string, mixed>  $changes
     * @return array<string, mixed>
     */
    private function withRoleTransition(User $account, array $changes): array
    {
        if (isset($changes['roles']) && ! array_key_exists('preferred_role', $changes)
            && in_array($account->preferred_role, User::LEGACY_BROKER_ROLES, true)
            && ! array_intersect($changes['roles'], User::LEGACY_BROKER_ROLES)) {
            $replacement = array_intersect(self::MARKETPLACE_ROLES, $changes['roles']);
            if (! $replacement) {
                throw ValidationException::withMessages(['roles' => 'Select a marketplace role for the transition.']);
            }
            $changes['preferred_role'] = reset($replacement);
        }

        return $changes;
    }

    /**
     * Sellers, hosts and professionals always keep the buyer role too.
     *
     * @param  list<string>  $roles
     * @return list<string>
     */
    private function withBuyerRole(array $roles): array
    {
        if (array_intersect(['seller', 'host', 'professional'], $roles) && ! in_array('buyer', $roles, true)) {
            $roles[] = 'buyer';
        }

        return $roles;
    }

    /**
     * @param  list<string>  $roles
     * @param  list<string>  $originalRoles
     */
    private function guardRoleChange(User $account, array $roles, array $originalRoles): void
    {
        $touchesRestricted = array_intersect($originalRoles, self::RESTRICTED_ROLES) || array_intersect($roles, self::RESTRICTED_ROLES);
        if ($touchesRestricted && ! $this->administrator->hasRole('super_admin')) {
            abort(403, 'You do not have permission to manage admin roles.');
        }
        if (in_array('admin', $roles, true) && ! in_array('admin', $originalRoles, true)) {
            abort_unless($account->status === 'active' && $account->email_verified_at, 409, 'Activate and email-verify the account before promotion.');
        }
    }

    /**
     * @param  array<string, mixed>  $changes
     * @param  list<string>  $originalRoles
     */
    private function recordChanges(User $account, array $changes, ?string $originalStatus, array $originalRoles, ?string $originalPreference): void
    {
        if (array_key_exists('status', $changes) && $changes['status'] !== $originalStatus) {
            ($this->recordAccountModerationAction)($this->administrator, $account, 'user_status_updated',
                ['status' => $originalStatus], ['status' => $changes['status']]);
        }
        if (array_key_exists('roles', $changes) || $originalPreference !== $account->preferred_role) {
            $newRoles = $account->getRoleNames()->values()->all();
            if ($newRoles !== $originalRoles || $originalPreference !== $account->preferred_role) {
                ($this->recordAccountModerationAction)($this->administrator, $account, 'user_roles_updated',
                    ['roles' => $originalRoles, 'preferred_role' => $originalPreference],
                    ['roles' => $newRoles, 'preferred_role' => $account->preferred_role]);
            }
        }
    }
}
