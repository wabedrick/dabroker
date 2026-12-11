<?php

namespace Tests\Feature\Admin;

use App\Http\Middleware\RequireAdministrator;
use App\Models\MarketplaceVerification;
use App\Models\Property;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Route;
use Illuminate\Support\Facades\Storage;
use Spatie\Permission\Models\Permission;
use Tests\TestCase;

class AdministratorBoundaryTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(BasePermissionsSeeder::class);
    }

    private function nonStaffWithLeakedPermissions(): User
    {
        $user = User::factory()->create(['preferred_role' => 'admin']);
        $user->assignRole('seller');
        $user->givePermissionTo(Permission::where('guard_name', 'web')->get());

        return $user;
    }

    public function test_every_admin_route_requires_an_assigned_administrator_role(): void
    {
        $count = 0;
        foreach (Route::getRoutes() as $route) {
            if (str_starts_with($route->uri(), 'api/v1/admin/')) {
                $this->assertContains(RequireAdministrator::class, $route->gatherMiddleware(), $route->uri());
                $count++;
            }
        }
        $this->assertGreaterThan(20, $count);
    }

    public function test_direct_permissions_and_preferred_role_do_not_allow_any_admin_feed(): void
    {
        $this->actingAs($this->nonStaffWithLeakedPermissions(), 'sanctum');
        foreach (['dashboard/stats', 'dashboard/analytics', 'users', 'properties', 'lodgings', 'moderation-logs',
            'deletion-requests', 'marketplace/verifications', 'marketplace/reports', 'marketplace/catalog',
            'marketplace/feature-flags', 'marketplace/listing-allowances', 'marketplace/payments'] as $path) {
            $this->getJson('/api/v1/admin/'.$path)->assertForbidden();
        }
    }

    public function test_non_staff_cannot_review_owners_download_evidence_or_moderate_accounts_and_listings(): void
    {
        $actor = $this->nonStaffWithLeakedPermissions();
        $target = User::factory()->create();
        $property = Property::factory()->create(['status' => 'pending']);
        $case = MarketplaceVerification::create(['kind' => 'identity', 'submitted_by' => $target->id]);
        $this->actingAs($actor, 'sanctum');
        $this->patchJson('/api/v1/admin/marketplace/verifications/'.$case->public_id, ['status' => 'approved'])->assertForbidden();
        $this->getJson('/api/v1/admin/marketplace/verifications/'.$case->public_id.'/documents/'.fake()->uuid())->assertForbidden();
        $this->postJson('/api/v1/admin/properties/'.$property->public_id.'/reject', ['reason' => 'Unauthorized moderation attempt'])->assertForbidden();
        $this->postJson('/api/v1/admin/users/'.$target->id.'/ban')->assertForbidden();
        $this->patchJson('/api/v1/admin/users/'.$target->id, ['roles' => ['admin']])->assertForbidden();
        $this->postJson('/api/v1/admin/users/'.$target->id.'/promote')->assertForbidden();
        $this->deleteJson('/api/v1/admin/users/'.$target->id, ['reason' => 'Unauthorized deletion attempt'])->assertForbidden();
        $this->postJson('/api/v1/admin/deletion-requests', ['target_type' => 'user', 'target_key' => (string) $target->id, 'reason' => 'Unauthorized deletion attempt'])->assertForbidden();
        $feature = \App\Enums\MarketplaceFeature::cases()[0]->value;
        $this->putJson('/api/v1/admin/marketplace/feature-flags/default/'.$feature, ['enabled' => true])->assertForbidden();
        $this->postJson('/api/v1/admin/marketplace/listing-allowances', [])->assertForbidden();
        $this->assertSame('pending', $case->fresh()->status);
        $this->assertSame('pending', $property->fresh()->status->value);
        $this->assertSame('active', $target->fresh()->status);
        $this->assertFalse($target->fresh()->hasRole('admin'));
        $this->assertDatabaseCount('moderation_deletion_requests', 0);
    }

    public function test_leaked_property_permission_cannot_bypass_ownership_outside_admin_routes(): void
    {
        $actor = $this->nonStaffWithLeakedPermissions();
        $property = Property::factory()->create(['status' => 'pending']);
        $this->actingAs($actor, 'sanctum')->getJson('/api/v1/owner/properties/'.$property->public_id.'/rooms')->assertForbidden();
        $this->patchJson('/api/v1/owner/properties/'.$property->public_id, ['title' => 'Unauthorized change'])->assertForbidden();
        $this->assertNotSame('Unauthorized change', $property->fresh()->title);
    }

    public function test_ordinary_owner_can_request_their_own_verification_but_cannot_approve_it(): void
    {
        Storage::fake('private');
        $owner = User::factory()->create()->assignRole('seller');
        $id = $this->actingAs($owner, 'sanctum')->post('/api/v1/marketplace/verifications', [
            'kind' => 'identity', 'consent' => true, 'consent_version' => config('marketplace.consent_version'),
            'documents' => [UploadedFile::fake()->image('identity.jpg')],
        ], ['Accept' => 'application/json'])->assertCreated()->json('data.id');
        $this->getJson('/api/v1/marketplace/verifications')->assertOk()->assertJsonPath('data.0.id', $id);
        $this->patchJson('/api/v1/admin/marketplace/verifications/'.$id, ['status' => 'approved'])->assertForbidden();
        $this->getJson('/api/v1/admin/marketplace/verifications')->assertForbidden();
    }

    public function test_staff_roles_retain_access_and_revoked_role_loses_access_immediately(): void
    {
        foreach (['admin', 'super_admin'] as $role) {
            $user = User::factory()->create()->assignRole($role);
            $this->actingAs($user, 'sanctum')->getJson('/api/v1/admin/marketplace/verifications')->assertOk();
            $user->givePermissionTo('admin.verify_users');
            $user->removeRole($role);
            $this->getJson('/api/v1/admin/marketplace/verifications')->assertForbidden();
        }
    }

    public function test_registration_profile_and_owner_capabilities_cannot_grant_staff_roles(): void
    {
        foreach (['admin', 'super_admin'] as $role) {
            $this->postJson('/api/v1/auth/register', ['name' => 'Example account', 'email' => $role.'@example.test',
                'password' => 'ExamplePass123!', 'password_confirmation' => 'ExamplePass123!', 'preferred_role' => $role])->assertUnprocessable();
        }
        $user = User::factory()->create()->assignRole('buyer');
        $this->actingAs($user, 'sanctum')->putJson('/api/v1/profile', ['roles' => ['super_admin'],
            'permissions' => ['admin.verify_users'], 'preferred_role' => 'admin'])->assertOk();
        $this->postJson('/api/v1/marketplace/owner-capabilities', ['capability' => 'admin'])->assertUnprocessable();
        $this->assertFalse($user->fresh()->hasAnyRole(['admin', 'super_admin']));
        $this->assertFalse($user->fresh()->can('admin.verify_users'));
    }
}
