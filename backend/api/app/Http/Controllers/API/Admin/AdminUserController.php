<?php

namespace App\Http\Controllers\API\Admin;

use App\Http\Controllers\Controller;
use App\Http\Requests\Admin\UpdateUserRequest;
use App\Http\Resources\UserResource;
use App\Models\ModerationLog;
use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Support\Arr;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;

class AdminUserController extends Controller
{
    public function index(Request $request): AnonymousResourceCollection
    {
        $users = User::query()
            ->with(['roles', 'permissions', 'media'])
            ->withAvg('ratings as average_rating', 'rating')
            ->withCount('ratings')
            ->when($request->search, function ($query, $search) {
                $query->where('name', 'like', "%{$search}%")
                    ->orWhere('email', 'like', "%{$search}%");
            })
            ->when($request->role, function ($query, $role) {
                $query->role($role);
            })
            ->latest()
            ->paginate(20);

        return UserResource::collection($users);
    }

    public function show(User $user): UserResource
    {
        return new UserResource($user->load(['roles', 'permissions', 'properties']));
    }

    public function update(UpdateUserRequest $request, User $user): UserResource
    {
        DB::transaction(function () use ($request, $user): void {
            $this->applyUserUpdate(User::whereKey($user->id)->lockForUpdate()->firstOrFail(), $request->validated());
        }, 3);

        return new UserResource($user->fresh(['roles', 'permissions', 'properties']));
    }

    private function applyUserUpdate(User $user, array $data): void
    {
        $originalStatus = $user->status;
        $originalPreference = $user->preferred_role;
        $originalRoles = $user->getRoleNames()->values()->all();

        $this->authorizePrivilegedTarget($user);

        if ($user->id === Auth::id()) {
            abort_if(isset($data['status']) && $data['status'] !== 'active', 403, 'You cannot disable your own administrator account.');
            abort_if(isset($data['roles']) && $user->hasRole('super_admin') && ! in_array('super_admin', $data['roles'], true), 403, 'You cannot remove your own super-admin role.');
        }

        $newLegacyRoles = array_intersect(array_diff($data['roles'] ?? [], $originalRoles), User::LEGACY_BROKER_ROLES);
        if ($newLegacyRoles || (isset($data['preferred_role']) && $data['preferred_role'] !== $user->preferred_role
            && in_array($data['preferred_role'], User::LEGACY_BROKER_ROLES, true))) {
            throw \Illuminate\Validation\ValidationException::withMessages(['roles' => 'New broker assignments are closed.']);
        }
        if (isset($data['roles']) && ! array_key_exists('preferred_role', $data)
            && in_array($user->preferred_role, User::LEGACY_BROKER_ROLES, true)
            && ! array_intersect($data['roles'], User::LEGACY_BROKER_ROLES)) {
            $replacement = array_intersect(['seller', 'host', 'professional', 'buyer'], $data['roles']);
            if (! $replacement) {
                throw \Illuminate\Validation\ValidationException::withMessages(['roles' => 'Select a marketplace role for the transition.']);
            }
            $data['preferred_role'] = reset($replacement);
        }

        if (array_key_exists('roles', $data)) {
            if (array_intersect(['seller', 'host', 'professional'], $data['roles']) && ! in_array('buyer', $data['roles'], true)) {
                $data['roles'][] = 'buyer';
            }
            $restrictedRoles = ['admin', 'super_admin'];
            $targetHasRestrictedRole = ! empty(array_intersect($originalRoles, $restrictedRoles));
            $newHasRestrictedRole = ! empty(array_intersect($data['roles'], $restrictedRoles));

            /** @var \App\Models\User $currentUser */
            $currentUser = Auth::user();

            if (($targetHasRestrictedRole || $newHasRestrictedRole) && ! $currentUser->hasRole('super_admin')) {
                abort(403, 'You do not have permission to manage admin roles.');
            }
            if (in_array('admin', $data['roles'], true) && ! in_array('admin', $originalRoles, true)) {
                abort_unless($user->status === 'active' && $user->email_verified_at, 409, 'Activate and email-verify the account before promotion.');
            }
        }

        if ($user->hasLegacyListingRole()) {
            $user->forceFill(['legacy_listing_manager' => true]);
        }
        $user->fill(Arr::only($data, ['name', 'email', 'phone', 'country_code', 'bio', 'status', 'preferred_role', 'metadata']));
        if ($user->isDirty()) {
            $user->save();
        }
        if ($user->status !== $originalStatus && $user->status !== 'active') {
            $user->tokens()->delete();
        }

        if (array_key_exists('roles', $data)) {
            $user->syncRoles($data['roles']);
        }

        if (array_key_exists('status', $data) && $data['status'] !== $originalStatus) {
            $this->logUserModeration(
                $user,
                'user_status_updated',
                null,
                ['status' => $originalStatus],
                ['status' => $data['status']],
            );
        }

        if (array_key_exists('roles', $data) || $originalPreference !== $user->preferred_role) {
            $newRoles = $user->getRoleNames()->values()->all();
            if ($newRoles !== $originalRoles || $originalPreference !== $user->preferred_role) {
                $this->logUserModeration(
                    $user,
                    'user_roles_updated',
                    null,
                    ['roles' => $originalRoles, 'preferred_role' => $originalPreference],
                    ['roles' => $newRoles, 'preferred_role' => $user->preferred_role],
                );
            }
        }

    }

    public function ban(User $user): UserResource
    {
        $this->authorizePrivilegedTarget($user);
        abort_if($user->id === Auth::id(), 403, 'You cannot ban your own account.');

        $previousStatus = $user->status;

        $user->update(['status' => 'banned']);
        $user->tokens()->delete(); // Revoke all tokens

        $this->logUserModeration(
            $user,
            'user_banned',
            null,
            ['status' => $previousStatus],
            ['status' => 'banned'],
        );

        return new UserResource($user->load(['roles', 'permissions']));
    }

    public function activate(User $user): UserResource
    {
        $this->authorizePrivilegedTarget($user);

        $previousStatus = $user->status;

        $user->update(['status' => 'active']);

        $this->logUserModeration(
            $user,
            'user_activated',
            null,
            ['status' => $previousStatus],
            ['status' => 'active'],
        );

        return new UserResource($user->load(['roles', 'permissions']));
    }

    public function promote(Request $request, User $user): UserResource
    {
        abort_unless($request->user()->hasRole('super_admin'), 403, 'Only a super admin can promote administrators.');
        DB::transaction(function () use ($user): void {
            $target = User::whereKey($user->id)->lockForUpdate()->firstOrFail();
            abort_unless($target->status === 'active' && $target->email_verified_at, 409, 'Activate and email-verify the account before promotion.');
            abort_if($target->hasRole('super_admin'), 409, 'This account is already a super admin.');
            $before = $target->getRoleNames()->all();
            if (! $target->hasRole('admin')) {
                $target->assignRole('admin');
                $this->logUserModeration($target, 'user_promoted_to_admin', null, ['roles' => $before], ['roles' => $target->getRoleNames()->all()]);
            }
        }, 3);

        return new UserResource($user->fresh(['roles', 'permissions']));
    }

    public function destroy(Request $request, User $user, \App\Services\ModerationDeletionService $service): \Illuminate\Http\JsonResponse
    {
        $data = $request->validate(['reason' => 'required|string|min:5|max:1000']);
        $case = $service->request($request->user(), 'user', (string) $user->id, $data['reason']);

        return response()->json(['message' => 'Deletion requested. A super admin must approve it.', 'data' => $case], 202);
    }

    private function authorizePrivilegedTarget(User $user): void
    {
        abort_if(
            $user->hasAnyRole(['admin', 'super_admin']) && ! Auth::user()->hasRole('super_admin'),
            403,
            'You do not have permission to manage this account.',
        );
    }

    private function logUserModeration(
        User $user,
        string $action,
        ?string $reason,
        array $oldValues,
        array $newValues
    ): void {
        ModerationLog::create([
            'moderatable_type' => User::class,
            'moderatable_id' => $user->id,
            'moderatable_public_id' => (string) $user->id,
            'performed_by' => Auth::id(),
            'action' => $action,
            'previous_status' => $oldValues['status'] ?? null,
            'new_status' => $newValues['status'] ?? null,
            'reason' => $reason,
            'old_values' => $oldValues,
            'new_values' => $newValues,
        ]);
    }
}
