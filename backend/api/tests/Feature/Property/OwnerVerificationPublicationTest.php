<?php

namespace Tests\Feature\Property;

use App\Models\MarketplaceVerification;
use App\Models\Property;
use App\Models\User;
use App\Services\MarketplaceVerificationService;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class OwnerVerificationPublicationTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(BasePermissionsSeeder::class);
    }

    private function owner(): User
    {
        $owner = User::factory()->create(['preferred_role' => 'seller']);
        $owner->assignRole('seller');

        return $owner;
    }

    private function identity(User $owner, string $status = 'approved', int $ageDays = 0): MarketplaceVerification
    {
        $case = MarketplaceVerification::create(['submitted_by' => $owner->id, 'kind' => 'identity',
            'subject_fingerprint' => app(MarketplaceVerificationService::class)->identityFingerprint($owner),
            'status' => $status, 'reviewed_at' => $status === 'approved' ? now()->subDays($ageDays) : null]);
        $case->evidence()->create(['disk' => 'private', 'path' => 'test-owner-identity.encrypted', 'content_type' => 'image/png']);

        return $case;
    }

    private function payload(): array
    {
        return ['title' => 'Example house', 'type' => 'house', 'category' => 'sale', 'price' => 250000000,
            'currency' => 'UGX', 'city' => 'Kampala', 'country' => 'Uganda',
            'metadata' => ['bedrooms' => 3, 'bathrooms' => 2, 'tenure' => 'mailo', 'title_status' => 'available']];
    }

    public function test_email_verification_and_client_flags_do_not_verify_an_owner(): void
    {
        $owner = $this->owner();
        $payload = $this->payload();
        $payload['status'] = 'approved';
        $payload['owner_verified'] = true;
        $payload['metadata']['owner_verified'] = true;
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/owner/properties', $payload)
            ->assertCreated()->assertJsonPath('data.status', 'pending')
            ->assertJsonPath('data.identity_checks.identity_verified', false);
        $this->getJson('/api/v1/marketplace/verifications')->assertJsonPath('owner_verified', false);
    }

    public function test_owner_verification_is_reused_for_all_new_properties_without_expiry_or_inspection_claims(): void
    {
        $owner = $this->owner();
        $this->identity($owner, ageDays: 800);
        $this->actingAs($owner, 'sanctum');
        for ($index = 0; $index < 2; $index++) {
            $id = $this->postJson('/api/v1/owner/properties', $this->payload())
                ->assertCreated()->assertJsonPath('data.status', 'approved')
                ->assertJsonPath('data.approved_by', null)
                ->assertJsonPath('data.identity_checks.identity_verified', true)
                ->assertJsonPath('data.identity_checks.physically_inspected', false)
                ->assertJsonPath('data.ownership_evidence_reviewed', false)->json('data.id');
            $this->getJson('/api/v1/properties/'.$id)->assertOk();
        }
        $this->assertDatabaseCount('marketplace_verifications', 1);
        $this->assertDatabaseCount('properties', 2);
        $this->assertDatabaseHas('moderation_logs', ['action' => 'property_auto_approved']);
        $this->getJson('/api/v1/marketplace/verifications')->assertJsonPath('owner_verified', true);
    }

    public function test_owner_approval_releases_pending_properties_and_suspension_withdraws_them(): void
    {
        $owner = $this->owner();
        $pending = Property::factory()->create(['owner_id' => $owner->id, 'status' => 'pending']);
        $rejected = Property::factory()->create(['owner_id' => $owner->id, 'status' => 'rejected']);
        $other = Property::factory()->create(['status' => 'pending']);
        $case = $this->identity($owner, 'pending');
        $reviewer = User::factory()->create();
        $reviewer->assignRole('admin');
        $url = '/api/v1/admin/marketplace/verifications/'.$case->public_id;
        $this->actingAs($reviewer, 'sanctum')->patchJson($url, ['status' => 'approved'])->assertOk();
        $this->assertSame('approved', $pending->fresh()->status->value);
        $this->assertSame('rejected', $rejected->fresh()->status->value);
        $this->assertSame('pending', $other->fresh()->status->value);
        $this->patchJson($url, ['status' => 'suspended', 'reason' => 'Owner review revoked'])->assertOk();
        $this->assertSame('pending', $pending->fresh()->status->value);
        $this->assertDatabaseHas('moderation_logs', ['action' => 'property_owner_verification_suspended']);
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/owner/properties', $this->payload())
            ->assertCreated()->assertJsonPath('data.status', 'pending');
    }

    public function test_approved_owner_can_complete_photo_uploads_and_edit_without_repeated_property_review(): void
    {
        Storage::fake('public');
        $owner = $this->owner();
        $this->identity($owner);
        $this->actingAs($owner, 'sanctum');
        $id = $this->postJson('/api/v1/owner/properties', $this->payload())->assertCreated()->json('data.id');
        $this->post('/api/v1/owner/properties/'.$id.'/media', ['file' => UploadedFile::fake()->image('house.png', 16, 8)], ['Accept' => 'application/json'])->assertCreated();
        $this->patchJson('/api/v1/owner/properties/'.$id, ['address' => 'Updated address'])
            ->assertOk()->assertJsonPath('data.status', 'approved');
        $this->patchJson('/api/v1/owner/properties/'.$id, ['is_available' => false])->assertOk();
        $this->patchJson('/api/v1/owner/properties/'.$id, ['is_available' => true])->assertOk();
    }

    public function test_unverified_owner_cannot_be_approved_by_property_review_alone(): void
    {
        $owner = $this->owner();
        $property = Property::factory()->create(['owner_id' => $owner->id, 'status' => 'pending']);
        foreach (['admin', 'super_admin'] as $role) {
            $reviewer = User::factory()->create();
            $reviewer->assignRole($role);
            $this->actingAs($reviewer, 'sanctum')->postJson('/api/v1/admin/properties/'.$property->public_id.'/approve')
                ->assertUnprocessable()->assertJsonValidationErrors('verification')
                ->assertJsonPath('errors.verification.0', 'Approve the listing manager’s identity evidence.');
            $this->assertSame('pending', $property->fresh()->status->value);
        }
    }

    public function test_admin_and_super_admin_can_approve_a_verified_owners_pending_property(): void
    {
        $owner = $this->owner();
        $this->identity($owner);
        foreach (['admin', 'super_admin'] as $role) {
            $property = Property::factory()->create(['owner_id' => $owner->id, 'status' => 'pending']);
            $reviewer = User::factory()->create();
            $reviewer->assignRole($role);
            $this->actingAs($reviewer, 'sanctum')->postJson('/api/v1/admin/properties/'.$property->public_id.'/approve')
                ->assertOk()->assertJsonPath('data.status', 'approved');
            $this->assertSame($reviewer->id, $property->fresh()->approved_by);
        }
    }

    public function test_a_later_rejection_or_identity_change_does_not_reuse_old_approval(): void
    {
        $owner = $this->owner();
        $this->identity($owner);
        $this->identity($owner, 'rejected');
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/owner/properties', $this->payload())
            ->assertCreated()->assertJsonPath('data.status', 'pending');
        $this->identity($owner);
        $owner->update(['name' => 'Changed legal identity']);
        $this->actingAs($owner->fresh(), 'sanctum')->postJson('/api/v1/owner/properties', $this->payload())
            ->assertCreated()->assertJsonPath('data.status', 'pending');
    }

    public function test_automatic_approval_respects_owner_limits_without_leaving_a_partial_listing(): void
    {
        $this->seed(\Database\Seeders\UgandaMarketplaceSeeder::class);
        \App\Models\MarketplaceFeatureFlag::create(['scope' => 'UG', 'feature' => 'subscription_enforcement', 'enabled' => true]);
        $owner = $this->owner();
        $this->identity($owner);
        Property::factory()->count(3)->create(['owner_id' => $owner->id, 'country' => 'Uganda', 'status' => 'approved', 'is_available' => true]);
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/owner/properties', $this->payload())
            ->assertUnprocessable()->assertJsonValidationErrors('listing_limit');
        $this->assertDatabaseCount('properties', 3);
    }

    public function test_organization_authority_cannot_be_bypassed_by_verified_personal_identity(): void
    {
        $owner = $this->owner();
        $this->identity($owner);
        $organization = \App\Models\PropertyOrganization::create(['representative_id' => $owner->id, 'legal_name' => 'Unapproved organization']);
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/owner/properties', [...$this->payload(), 'organization' => $organization->public_id])->assertForbidden();
        $this->assertDatabaseCount('properties', 0);
    }

    public function test_existing_verified_owner_pending_listings_can_be_published_without_new_verification(): void
    {
        $owner = $this->owner();
        $this->identity($owner, ageDays: 800);
        $property = Property::factory()->create(['owner_id' => $owner->id, 'status' => 'pending']);
        $unverified = Property::factory()->create(['status' => 'pending']);
        $this->artisan('properties:approve-verified-owners', ['--dry-run' => true])->assertSuccessful();
        $this->assertSame('pending', $property->fresh()->status->value);
        $this->artisan('properties:approve-verified-owners')->assertSuccessful();
        $this->assertSame('approved', $property->fresh()->status->value);
        $this->assertSame('pending', $unverified->fresh()->status->value);
        $this->assertDatabaseCount('marketplace_verifications', 1);
        $this->artisan('properties:approve-verified-owners')->assertSuccessful();
        $this->assertDatabaseCount('moderation_logs', 1);
    }

    public function test_owner_cannot_approve_their_own_identity(): void
    {
        $owner = $this->owner();
        $owner->givePermissionTo('admin.verify_users');
        $owner->assignRole(\Spatie\Permission\Models\Role::findOrCreate('admin', 'web'));
        $case = $this->identity($owner, 'pending');
        $this->actingAs($owner, 'sanctum')->patchJson('/api/v1/admin/marketplace/verifications/'.$case->public_id, ['status' => 'approved'])->assertForbidden();
    }
}
