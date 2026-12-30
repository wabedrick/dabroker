<?php

namespace Database\Seeders;

use App\Models\User;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Hash;
use RuntimeException;

class DemoAdminSeeder extends Seeder
{
    public function run(): void
    {
        // The passwords here are public, because the code is.
        if (app()->isProduction() && ! env('ADMIN_PASSWORD')) {
            throw new RuntimeException('Demo accounts are not allowed in production.');
        }
        $email = env('ADMIN_EMAIL', 'admin@example.com');
        $admin = User::updateOrCreate(
            ['email' => $email],
            [
                'name' => env('ADMIN_NAME', 'Demo Admin'),
                'phone' => env('ADMIN_PHONE', '+256700000999'),
                'country_code' => env('ADMIN_COUNTRY_CODE', '+256'),
                'password' => Hash::make(env('ADMIN_PASSWORD', 'Admin#1234')),
                'status' => 'active',
                'email_verified_at' => now(),
                'preferred_role' => 'admin',
            ],
        );

        // Assign super_admin role for both guards
        foreach (['web', 'api'] as $guard) {
            $role = \Spatie\Permission\Models\Role::where('name', 'super_admin')
                ->where('guard_name', $guard)
                ->first();

            if ($role && ! $admin->hasRole($role)) {
                $admin->assignRole($role);
            }
        }
    }
}
