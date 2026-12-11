<?php

namespace Tests\Feature\Admin;

use App\Models\Lodging;
use App\Models\Property;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class AdministrationWorkflowTest extends TestCase
{
    use RefreshDatabase;

    private User $admin;

    private User $super;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(BasePermissionsSeeder::class);
        $this->admin = User::factory()->create()->assignRole('admin');
        $this->super = User::factory()->create()->assignRole('super_admin');
    }

    private function requestDeletion(string $kind, string $key): string
    {
        return $this->actingAs($this->admin, 'sanctum')->postJson('/api/v1/admin/deletion-requests', [
            'target_type' => $kind, 'target_key' => $key, 'reason' => 'Confirmed duplicate test record.',
        ])->assertAccepted()->json('data.public_id');
    }

    public function test_only_super_admin_can_promote_and_new_admin_gets_normal_admin_access(): void
    {
        $user = User::factory()->create()->assignRole('buyer', 'seller');
        $url = '/api/v1/admin/users/'.$user->id.'/promote';
        $this->actingAs($this->admin, 'sanctum')->postJson($url)->assertForbidden();
        $this->admin->givePermissionTo('admin.manage_admins');
        $this->postJson($url)->assertForbidden();
        $this->patchJson('/api/v1/admin/users/'.$user->id, ['roles' => ['admin']])->assertForbidden();
        $this->actingAs($this->super, 'sanctum')->postJson($url)->assertOk()->assertJsonFragment(['admin']);
        $this->assertTrue($user->fresh()->hasAllRoles(['buyer', 'seller', 'admin']));
        $this->actingAs($user->fresh(), 'sanctum')->getJson('/api/v1/admin/dashboard/stats')->assertOk();
        $this->getJson('/api/v1/admin/marketplace/verifications')->assertOk();
        $this->postJson('/api/v1/admin/users/'.$this->admin->id.'/promote')->assertForbidden();
        $this->assertDatabaseHas('moderation_logs', ['action' => 'user_promoted_to_admin', 'performed_by' => $this->super->id]);
    }

    public function test_super_admin_cannot_promote_an_unverified_or_inactive_account_or_lock_themself_out(): void
    {
        $user = User::factory()->unverified()->create();
        $this->actingAs($this->super, 'sanctum')->postJson('/api/v1/admin/users/'.$user->id.'/promote')->assertConflict();
        $this->patchJson('/api/v1/admin/users/'.$this->super->id, ['roles' => ['buyer']])->assertForbidden();
        $this->postJson('/api/v1/admin/users/'.$this->super->id.'/ban')->assertForbidden();
    }

    public function test_admin_user_delete_creates_pending_request_without_deleting_and_super_approval_revokes_access(): void
    {
        $user = User::factory()->create();
        $token = $user->createToken('test-device');
        $property = Property::factory()->create(['owner_id' => $user->id, 'status' => 'approved']);
        $lodging = Lodging::factory()->create(['host_id' => $user->id, 'status' => 'approved']);
        $response = $this->actingAs($this->admin, 'sanctum')->deleteJson('/api/v1/admin/users/'.$user->id, ['reason' => 'Duplicate account confirmed.'])->assertAccepted();
        $id = $response->json('data.public_id');
        $this->assertNotNull(User::find($user->id));
        $this->assertDatabaseHas('personal_access_tokens', ['id' => $token->accessToken->id]);
        $url = '/api/v1/admin/deletion-requests/'.$id;
        $this->patchJson($url, ['status' => 'approved'])->assertForbidden();
        $this->actingAs($this->super, 'sanctum')->patchJson($url, ['status' => 'approved'])->assertOk();
        $this->assertSoftDeleted($user);
        $this->assertNull(User::find($user->id));
        $this->assertDatabaseMissing('personal_access_tokens', ['id' => $token->accessToken->id]);
        $this->assertFalse($property->fresh()->is_available);
        $this->assertFalse($lodging->fresh()->is_available);
        $this->assertDatabaseHas('properties', ['id' => $property->id, 'owner_id' => $user->id]);
        $this->patchJson($url, ['status' => 'approved'])->assertConflict();
    }

    public function test_property_and_lodging_deletion_require_approval_and_are_soft_deletes(): void
    {
        foreach (['property' => Property::factory()->create(), 'lodging' => Lodging::factory()->create()] as $kind => $target) {
            $id = $this->requestDeletion($kind, $target->public_id);
            $this->assertFalse($target->fresh()->trashed());
            $this->actingAs($this->super, 'sanctum')->patchJson('/api/v1/admin/deletion-requests/'.$id, ['status' => 'approved'])->assertOk();
            $this->assertSoftDeleted($target);
        }
        $this->assertDatabaseCount('moderation_deletion_requests', 2);
        $this->assertDatabaseHas('moderation_logs', ['action' => 'deletion_approved']);
    }

    public function test_rejection_preserves_target_requires_reason_and_allows_new_request(): void
    {
        $target = Property::factory()->create();
        $id = $this->requestDeletion('property', $target->public_id);
        $this->assertSame($id, $this->requestDeletion('property', $target->public_id));
        $this->assertDatabaseCount('moderation_deletion_requests', 1);
        $url = '/api/v1/admin/deletion-requests/'.$id;
        $this->actingAs($this->super, 'sanctum')->patchJson($url, ['status' => 'rejected'])->assertUnprocessable();
        $this->patchJson($url, ['status' => 'rejected', 'reason' => 'Insufficient evidence to delete.'])->assertOk();
        $this->assertFalse($target->fresh()->trashed());
        $this->assertNotSame($id, $this->requestDeletion('property', $target->public_id));
    }

    public function test_non_admins_cannot_request_or_review_and_protected_accounts_cannot_be_deleted(): void
    {
        $user = User::factory()->create();
        $this->actingAs($user, 'sanctum')->getJson('/api/v1/admin/deletion-requests')->assertForbidden();
        $this->postJson('/api/v1/admin/deletion-requests', ['target_type' => 'user', 'target_key' => (string) $user->id, 'reason' => 'Delete my account.'])->assertForbidden();
        foreach ([$this->admin, $this->super] as $protected) {
            $this->actingAs($this->admin, 'sanctum')->deleteJson('/api/v1/admin/users/'.$protected->id, ['reason' => 'Delete test account.'])->assertForbidden();
        }
        $this->assertDatabaseCount('moderation_deletion_requests', 0);
    }

    public function test_legacy_property_owner_endpoint_cannot_bypass_staff_approval(): void
    {
        $property = Property::factory()->create();
        $this->actingAs($this->admin, 'sanctum')->deleteJson('/api/v1/owner/properties/'.$property->public_id)->assertForbidden();
        $this->assertFalse($property->fresh()->trashed());
    }

    public function test_owner_submits_private_evidence_admin_finds_and_approves_it_once(): void
    {
        \Illuminate\Support\Facades\Storage::fake('private');
        $owner = User::factory()->create()->assignRole('seller');
        $pending = Property::factory()->create(['owner_id' => $owner->id, 'status' => 'pending']);
        $id = $this->actingAs($owner, 'sanctum')->post('/api/v1/marketplace/verifications', [
            'kind' => 'identity', 'consent' => true, 'consent_version' => config('marketplace.consent_version'),
            'documents' => [\Illuminate\Http\UploadedFile::fake()->image('identity.jpg')],
        ], ['Accept' => 'application/json'])->assertCreated()->json('data.id');
        $this->getJson('/api/v1/admin/marketplace/verifications?kind=identity')->assertForbidden();
        $queue = $this->actingAs($this->admin, 'sanctum')->getJson('/api/v1/admin/marketplace/verifications?kind=identity&status=pending')
            ->assertOk()->assertJsonCount(1, 'data')->assertJsonPath('data.0.applicant.name', $owner->name)
            ->assertJsonPath('data.0.id', $id)->assertJsonMissingPath('data.0.documents.0.path');
        $document = $queue->json('data.0.documents.0');
        $this->get('/api/v1/admin/marketplace/verifications/'.$id.'/documents/'.$document)->assertOk()->assertHeader('Content-Type', 'application/octet-stream');
        $this->patchJson('/api/v1/admin/marketplace/verifications/'.$id, ['status' => 'approved'])->assertOk();
        $this->assertSame('approved', $pending->fresh()->status->value);
        $this->actingAs($owner, 'sanctum')->getJson('/api/v1/marketplace/verifications')->assertOk()->assertJsonPath('owner_verified', true);
        $this->postJson('/api/v1/owner/properties', ['title' => 'Second owner property', 'type' => 'land', 'category' => 'sale',
            'price' => 50000000, 'currency' => 'UGX', 'city' => 'Kampala', 'country' => 'Uganda', 'size' => 1, 'size_unit' => 'acres',
            'metadata' => ['tenure' => 'mailo', 'title_status' => 'available', 'land_use' => 'residential'],
        ])->assertCreated()->assertJsonPath('data.status', 'approved');
    }

    public function test_admin_cannot_approve_or_access_their_own_identity_evidence(): void
    {
        $case = \App\Models\MarketplaceVerification::create(['kind' => 'identity', 'submitted_by' => $this->admin->id,
            'subject_fingerprint' => app(\App\Services\MarketplaceVerificationService::class)->identityFingerprint($this->admin)]);
        $this->actingAs($this->admin, 'sanctum')->patchJson('/api/v1/admin/marketplace/verifications/'.$case->public_id,
            ['status' => 'approved'])->assertForbidden();
    }
}
