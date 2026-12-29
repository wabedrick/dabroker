<?php

namespace App\Actions\User;

use App\Actions\Safety\AcceptPoliciesAction;
use App\Data\Registration;
use App\Models\User;
use App\Services\PolicyPages;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Support\Facades\DB;
use Spatie\Permission\Models\Role;

/** Creates a pending account with the buyer role plus the role it asked for. */
class RegisterUserAction
{
    public function __construct(private readonly AcceptPoliciesAction $acceptPoliciesAction, private readonly PolicyPages $policyPages) {}

    public function __invoke(Registration $registration): User
    {
        $role = $registration->preferredRole;
        $this->ensureRolesExist($role);

        $user = DB::transaction(function () use ($registration, $role): User {
            $user = User::create([
                'name' => $registration->name,
                'email' => $registration->email,
                'phone' => $registration->phone,
                'country_code' => $registration->countryCode,
                'preferred_role' => $role,
                'password' => $registration->password,
                'status' => 'pending',
                'bio' => $registration->bio,
                'metadata' => $registration->metadata,
            ]);
            $user->assignRole('buyer');
            if ($role !== 'buyer') {
                $user->assignRole($role);
            }
            // Agreeing to pages that are not published yet means nothing, so it is not recorded.
            if ($registration->acceptedPolicyVersion !== null && $this->policyPages->published()) {
                ($this->acceptPoliciesAction)($user, $registration->acceptedPolicyVersion);
            }

            return $user;
        });

        return $user->loadMissing(['roles.permissions', 'media']);
    }

    /** A fresh install may not have seeded its roles yet. */
    private function ensureRolesExist(string $requestedRole): void
    {
        $guard = (string) config('auth.defaults.guard', 'web');
        $required = array_values(array_unique(['buyer', $requestedRole]));
        $existing = Role::query()->where('guard_name', $guard)->whereIn('name', $required)->count();
        if ($existing < count($required)) {
            resolve(BasePermissionsSeeder::class)->run();
        }
    }
}
