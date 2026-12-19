<?php

namespace Tests\Feature\Admin;

use App\Models\ModerationLog;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Spatie\Permission\Models\Role;
use Tests\TestCase;

/** The rules that protect accounts when administrators edit them. */
class AdminAccountRulesTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(BasePermissionsSeeder::class);
    }

    private function staff(string $role): User
    {
        return User::factory()->create(['status' => 'active'])->assignRole($role);
    }

    private function edit(User $administrator, User $account, array $changes)
    {
        return $this->actingAs($administrator, 'sanctum')->patchJson("/api/v1/admin/users/{$account->id}", $changes);
    }

    public function test_administrators_cannot_lock_themselves_out(): void
    {
        $superAdmin = $this->staff('super_admin');

        $this->edit($superAdmin, $superAdmin, ['status' => 'banned'])->assertForbidden();
        $this->edit($superAdmin, $superAdmin, ['roles' => ['admin']])->assertForbidden();
        $this->actingAs($superAdmin, 'sanctum')->postJson("/api/v1/admin/users/{$superAdmin->id}/ban")->assertForbidden();
        $this->assertSame('active', $superAdmin->fresh()->status);
    }

    public function test_only_super_admins_manage_admin_roles_and_admin_accounts(): void
    {
        $admin = $this->staff('admin');
        $otherAdmin = $this->staff('admin');
        $seller = User::factory()->create(['status' => 'active'])->assignRole('seller');

        $this->edit($admin, $seller, ['roles' => ['seller', 'admin']])->assertForbidden();
        $this->edit($admin, $otherAdmin, ['name' => 'Renamed'])->assertForbidden();
        $this->actingAs($admin, 'sanctum')->postJson("/api/v1/admin/users/{$otherAdmin->id}/activate")->assertForbidden();
        $this->assertFalse($seller->fresh()->hasRole('admin'));
    }

    public function test_new_broker_roles_are_closed_and_former_brokers_move_to_a_marketplace_role(): void
    {
        Role::create(['name' => 'broker', 'guard_name' => 'web']);
        $superAdmin = $this->staff('super_admin');
        $buyer = User::factory()->create(['status' => 'active'])->assignRole('buyer');
        $this->edit($superAdmin, $buyer, ['roles' => ['buyer', 'broker']])
            ->assertUnprocessable()->assertJsonValidationErrors(['roles' => 'New broker assignments are closed.']);

        $broker = User::factory()->create(['status' => 'active', 'preferred_role' => 'broker'])->assignRole('broker');
        $this->edit($superAdmin, $broker, ['roles' => []])
            ->assertUnprocessable()->assertJsonValidationErrors(['roles' => 'Select a marketplace role for the transition.']);

        $this->edit($superAdmin, $broker, ['roles' => ['host']])->assertOk();
        $broker->refresh();
        $this->assertSame('host', $broker->preferred_role);
        $this->assertEqualsCanonicalizing(['host', 'buyer'], $broker->getRoleNames()->all(), 'hosts keep the buyer role');
        $this->assertTrue((bool) $broker->legacy_listing_manager);
        $this->assertDatabaseHas('moderation_logs', ['moderatable_id' => $broker->id, 'action' => 'user_roles_updated']);
    }

    public function test_status_changes_sign_out_the_account_and_are_logged(): void
    {
        $superAdmin = $this->staff('super_admin');
        $seller = User::factory()->create(['status' => 'active'])->assignRole('seller');
        $seller->createToken('phone');

        $this->edit($superAdmin, $seller, ['status' => 'suspended'])->assertOk();
        $this->assertSame(0, $seller->tokens()->count());
        $log = ModerationLog::where('moderatable_id', $seller->id)->where('action', 'user_status_updated')->sole();
        $this->assertSame($superAdmin->id, (int) $log->performed_by);
        $this->assertSame(['active', 'suspended'], [$log->previous_status, $log->new_status]);

        $this->actingAs($superAdmin, 'sanctum')->postJson("/api/v1/admin/users/{$seller->id}/activate")->assertOk();
        $this->assertSame('active', $seller->fresh()->status);
        $this->assertDatabaseHas('moderation_logs', ['moderatable_id' => $seller->id, 'action' => 'user_activated', 'performed_by' => $superAdmin->id]);
    }

    public function test_promotion_needs_an_active_verified_account(): void
    {
        $superAdmin = $this->staff('super_admin');
        $pending = User::factory()->create(['status' => 'pending'])->assignRole('buyer');

        $this->edit($superAdmin, $pending, ['roles' => ['buyer', 'admin']])->assertStatus(409);
        $this->assertFalse($pending->fresh()->hasRole('admin'));
    }
}
