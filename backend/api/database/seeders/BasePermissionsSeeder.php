<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;
use Spatie\Permission\Models\Permission;
use Spatie\Permission\Models\Role;
use Spatie\Permission\PermissionRegistrar;

class BasePermissionsSeeder extends Seeder
{
    /**
     * Run the database seeds.
     */
    public function run(): void
    {
        app(PermissionRegistrar::class)->forgetCachedPermissions();

        $guards = array_values(array_unique([
            'web',
            'api',
            (string) config('auth.defaults.guard', 'web'),
        ]));

        $permissions = [
            // Property lifecycle
            'properties.view',
            'properties.create',
            'properties.update',
            'properties.delete',
            'properties.approve',
            'properties.save',

            // Lodging lifecycle
            'lodgings.view',
            'lodgings.create',
            'lodgings.update',
            'lodgings.manage_availability',
            'lodgings.approve',

            // Bookings
            'bookings.create',
            'bookings.manage',
            'bookings.cancel',
            'bookings.review',



            // Messaging & notifications
            'messaging.initiate',
            'messaging.respond',
            'notifications.manage',

            // Admin & analytics
            'admin.verify_users',
            'admin.manage_users',
            'admin.view_reports',
            'admin.manage_settings',
            'marketplace.manage_rollout',
            'marketplace.manage_entitlements',
            'marketplace.manage_billing',
            'admin.manage_admins',
        ];

        foreach ($guards as $guard) {
            foreach ($permissions as $permission) {
                Permission::firstOrCreate([
                    'name' => $permission,
                    'guard_name' => $guard,
                ]);
            }

            $roles = [
                'buyer' => [
                    'properties.view',
                    'properties.save', // placeholder for saved listings
                    'bookings.create',
                    'bookings.manage',
                    'bookings.cancel',
                    'bookings.review',
                    'messaging.initiate',
                    'messaging.respond',
                    'notifications.manage',
                ],
                'seller' => [
                    'properties.view',
                    'properties.create',
                    'properties.update',
                    'properties.delete',
                    'messaging.respond',
                    'notifications.manage',
                ],
                'host' => [
                    'lodgings.view',
                    'lodgings.create',
                    'lodgings.update',
                    'lodgings.manage_availability',
                    'bookings.manage',
                    'messaging.respond',
                    'notifications.manage',
                ],

                'professional' => ['properties.view', 'messaging.initiate', 'messaging.respond', 'notifications.manage'],
                'admin' => array_diff($permissions, ['admin.manage_admins']),
                'super_admin' => $permissions,
            ];

            foreach ($roles as $role => $rolePermissions) {
                $roleModel = Role::firstOrCreate([
                    'name' => $role,
                    'guard_name' => $guard,
                ]);

                $roleModel->syncPermissions(array_intersect($permissions, $rolePermissions));
            }
        }

        app(PermissionRegistrar::class)->forgetCachedPermissions();
    }
}
