<?php

namespace Tests\Feature\Property;

use App\Models\MarketplaceFeatureFlag;
use App\Models\MarketplaceVerification;
use App\Models\ModerationLog;
use App\Models\Property;
use App\Models\User;
use App\Services\MarketplaceVerificationService;
use Database\Seeders\BasePermissionsSeeder;
use Database\Seeders\UgandaMarketplaceSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class InPersonOwnerVerificationTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(BasePermissionsSeeder::class);
    }

    private function payload(): array
    {
        return ['reason' => 'Met the owner and confirmed their identity during my site visit.', 'in_person_confirmed' => true];
    }

    private function url(Property $property): string
    {
        return '/api/v1/admin/marketplace/properties/'.$property->public_id.'/verify-owner-in-person';
    }

    public function test_super_admin_verifies_without_documents_and_the_review_is_reusable_audited_and_idempotent(): void
    {
        $owner = User::factory()->create()->assignRole('seller');
        $property = Property::factory()->create(['owner_id' => $owner->id, 'status' => 'pending']);
        $staff = User::factory()->create()->assignRole('super_admin');
        $id = $this->actingAs($staff, 'sanctum')->postJson($this->url($property), $this->payload())->assertOk()
            ->assertJsonPath('data.verification_method', 'in_person')->json('data.id');
        $case = MarketplaceVerification::where('public_id', $id)->firstOrFail();
        $this->assertSame($staff->id, $case->reviewed_by);
        $this->assertSame('not-applicable', $case->consent_version);
        $this->assertNotNull($case->reviewed_at);
        $this->assertDatabaseCount('marketplace_evidence', 0);
        $this->assertSame('approved', $property->fresh()->status->value);
        $log = ModerationLog::where('action', 'owner_verified_in_person')->sole();
        $this->assertSame($staff->id, $log->performed_by);
        $this->assertSame($this->payload()['reason'], $log->reason);
        $this->assertSame($property->public_id, $log->meta['property_id']);
        $this->postJson($this->url($property), $this->payload())->assertOk()->assertJsonPath('data.id', $id);
        $this->assertDatabaseCount('marketplace_verifications', 1);
        $this->assertSame(1, ModerationLog::where('action', 'owner_verified_in_person')->count());
        $this->getJson('/api/v1/admin/marketplace/verifications?property='.$property->public_id)
            ->assertOk()->assertJsonPath('owner_review.can_verify_in_person', false)
            ->assertJsonPath('owner_review.owner_verified', true)->assertJsonPath('data.0.verification_method', 'in_person');
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/owner/properties', [
            'title' => 'Another owner property', 'type' => 'house', 'category' => 'sale', 'price' => 250000000,
            'currency' => 'UGX', 'city' => 'Kampala', 'country' => 'Uganda',
            'metadata' => ['bedrooms' => 3, 'bathrooms' => 2, 'tenure' => 'mailo', 'title_status' => 'available'],
        ])->assertCreated()->assertJsonPath('data.status', 'approved')
            ->assertJsonPath('data.identity_checks.physically_inspected', false);
    }

    public function test_admin_and_non_staff_cannot_use_the_override_even_with_direct_permissions(): void
    {
        $property = Property::factory()->create(['status' => 'pending']);
        foreach (['admin', 'seller'] as $role) {
            $actor = User::factory()->create()->assignRole($role);
            $actor->givePermissionTo('admin.verify_users', 'admin.manage_admins');
            $this->actingAs($actor, 'sanctum')->postJson($this->url($property), $this->payload())->assertForbidden();
        }
        $this->assertDatabaseCount('marketplace_verifications', 0);
        $this->assertSame('pending', $property->fresh()->status->value);
    }

    public function test_self_review_is_still_blocked_and_confirmation_and_meaningful_reason_are_required(): void
    {
        $actor = User::factory()->create()->assignRole('super_admin');
        $own = Property::factory()->create(['owner_id' => $actor->id]);
        $this->actingAs($actor, 'sanctum')->postJson($this->url($own), $this->payload())->assertForbidden();
        $property = Property::factory()->create();
        foreach ([[], ['reason' => 'short', 'in_person_confirmed' => true],
            ['reason' => str_repeat(' ', 15), 'in_person_confirmed' => true],
            ['reason' => $this->payload()['reason'], 'in_person_confirmed' => false]] as $payload) {
            $this->postJson($this->url($property), $payload)->assertUnprocessable();
        }
        $this->assertDatabaseCount('marketplace_verifications', 0);
    }

    public function test_document_review_cannot_be_used_to_approve_an_empty_identity_case(): void
    {
        $owner = User::factory()->create();
        $case = MarketplaceVerification::create(['kind' => 'identity', 'submitted_by' => $owner->id,
            'subject_fingerprint' => app(MarketplaceVerificationService::class)->identityFingerprint($owner)]);
        foreach (['admin', 'super_admin'] as $role) {
            $actor = User::factory()->create()->assignRole($role);
            $this->actingAs($actor, 'sanctum')->patchJson('/api/v1/admin/marketplace/verifications/'.$case->public_id,
                ['status' => 'approved'])->assertUnprocessable()->assertJsonValidationErrors('documents');
        }
        $this->assertSame('pending', $case->fresh()->status);
    }

    public function test_in_person_review_supersedes_a_rejected_case_but_does_not_bypass_contact_or_listing_limits(): void
    {
        $this->seed(UgandaMarketplaceSeeder::class);
        MarketplaceFeatureFlag::create(['scope' => 'UG', 'feature' => 'subscription_enforcement', 'enabled' => true]);
        $owner = User::factory()->create()->assignRole('seller');
        MarketplaceVerification::create(['kind' => 'identity', 'submitted_by' => $owner->id, 'status' => 'rejected']);
        Property::factory()->count(3)->create(['owner_id' => $owner->id, 'status' => 'approved', 'country' => 'Uganda', 'is_available' => true]);
        $property = Property::factory()->create(['owner_id' => $owner->id, 'status' => 'pending', 'country' => 'Uganda', 'is_available' => true]);
        $actor = User::factory()->create()->assignRole('super_admin');
        $this->actingAs($actor, 'sanctum')->postJson($this->url($property), $this->payload())->assertOk();
        $this->assertSame('pending', $property->fresh()->status->value);
        $this->assertNotNull(app(MarketplaceVerificationService::class)->propertyOwnerApproval($owner->fresh()));
        $unverified = User::factory()->create(['email_verified_at' => null])->assignRole('seller');
        $pending = Property::factory()->create(['owner_id' => $unverified->id, 'status' => 'pending']);
        $this->postJson($this->url($pending), $this->payload())->assertOk();
        $this->assertNull(app(MarketplaceVerificationService::class)->propertyOwnerApproval($unverified->fresh()));
        $this->assertSame('pending', $pending->fresh()->status->value);
    }
}
