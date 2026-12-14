<?php

namespace Tests\Feature\Admin;

use App\Models\Lodging;
use App\Models\MarketplaceVerification;
use App\Models\Property;
use App\Models\User;
use App\Services\MarketplaceVerificationService;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class LodgingModerationFlowTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(BasePermissionsSeeder::class);
        config(['marketplace.enforce_verification' => true]);
    }

    private function admin(string $role = 'admin'): User
    {
        $user = User::factory()->create();
        $user->assignRole($role);

        return $user;
    }

    private function evidence(Lodging $lodging, string $kind, string $status = 'approved'): MarketplaceVerification
    {
        $service = app(MarketplaceVerificationService::class);

        return MarketplaceVerification::create([
            'kind' => $kind, 'submitted_by' => $lodging->host_id,
            'lodging_id' => $kind === 'ownership' ? $lodging->id : null,
            'status' => $status, 'reviewed_at' => $status === 'approved' ? now() : null,
            'subject_fingerprint' => $kind === 'ownership' ? $service->listingFingerprint($lodging) : $service->identityFingerprint($lodging->host),
        ]);
    }

    public function test_admin_and_super_admin_can_approve_verified_lodgings_and_log_the_decision(): void
    {
        foreach (['admin', 'super_admin'] as $role) {
            $lodging = Lodging::factory()->create();
            $this->evidence($lodging, 'identity');
            $this->evidence($lodging, 'ownership');
            $reviewer = $this->admin($role);
            $this->actingAs($reviewer, 'sanctum')->postJson('/api/v1/admin/lodgings/'.$lodging->public_id.'/approve')
                ->assertOk()->assertJsonPath('data.id', $lodging->public_id)->assertJsonPath('data.status', 'approved');
            $this->assertSame('approved', $lodging->fresh()->status);
            $this->assertDatabaseHas('moderation_logs', ['action' => 'lodging_approved', 'performed_by' => $reviewer->id]);
        }
    }

    public function test_incomplete_verification_returns_actionable_validation_and_preserves_pending_listing(): void
    {
        $lodging = Lodging::factory()->create();
        $this->actingAs($this->admin(), 'sanctum')->postJson('/api/v1/admin/lodgings/'.$lodging->public_id.'/approve')
            ->assertUnprocessable()->assertJsonValidationErrors('verification');
        $this->assertSame('pending', $lodging->fresh()->status);
        $this->assertDatabaseMissing('moderation_logs', ['action' => 'lodging_approved']);
    }

    public function test_scoped_review_returns_latest_host_and_ownership_cases_without_unrelated_applicants(): void
    {
        $lodging = Lodging::factory()->create();
        $this->evidence($lodging, 'identity', 'rejected');
        $latest = $this->evidence($lodging, 'identity', 'pending');
        $ownership = $this->evidence($lodging, 'ownership');
        $other = Lodging::factory()->create();
        $this->evidence($other, 'identity');
        $this->evidence($other, 'ownership');
        $response = $this->actingAs($this->admin(), 'sanctum')->getJson('/api/v1/admin/marketplace/verifications?lodging='.$lodging->public_id.'&status=rejected&kind=organization')
            ->assertOk()->assertJsonCount(2, 'data')->assertJsonPath('lodging_review.host.id', $lodging->host_id)
            ->assertJsonPath('lodging_review.lodging.public_id', $lodging->public_id)->assertJsonPath('lodging_review.publication_ready', false)
            ->assertHeader('Cache-Control', 'no-store, private');
        $this->assertEqualsCanonicalizing([$latest->public_id, $ownership->public_id], array_column($response->json('data'), 'id'));
    }

    public function test_review_without_submissions_still_identifies_host_and_requirements(): void
    {
        $lodging = Lodging::factory()->create();
        $this->actingAs($this->admin(), 'sanctum')->getJson('/api/v1/admin/marketplace/verifications?lodging='.$lodging->public_id)
            ->assertOk()->assertJsonCount(0, 'data')->assertJsonPath('lodging_review.host.id', $lodging->host_id)
            ->assertJsonCount(2, 'lodging_review.requirements');
    }

    public function test_non_staff_cannot_review_or_moderate_even_with_direct_permissions(): void
    {
        $user = User::factory()->create(['preferred_role' => 'admin']);
        $user->givePermissionTo(['properties.approve', 'admin.verify_users']);
        $lodging = Lodging::factory()->create();
        $this->actingAs($user, 'sanctum');
        $this->getJson('/api/v1/admin/marketplace/verifications?lodging='.$lodging->public_id)->assertForbidden();
        $this->postJson('/api/v1/admin/lodgings/'.$lodging->public_id.'/approve')->assertForbidden();
        $this->postJson('/api/v1/admin/lodgings/'.$lodging->public_id.'/reject', ['reason' => 'Example reason'])->assertForbidden();
    }

    public function test_admin_feed_includes_photos_and_distinct_review_contexts_cannot_be_combined(): void
    {
        Storage::fake('public');
        $lodging = Lodging::factory()->create();
        $lodging->addMedia(UploadedFile::fake()->image('stay.jpg', 16, 16))->toMediaCollection('gallery', 'public');
        $this->actingAs($this->admin(), 'sanctum')->getJson('/api/v1/admin/lodgings?status=pending')
            ->assertOk()->assertHeader('Cache-Control', 'no-store, private')
            ->assertJsonCount(1, 'data.0.media')->assertJsonStructure(['data' => [['media' => [['url']]]]]);
        $property = Property::factory()->create();
        $this->getJson('/api/v1/admin/marketplace/verifications?lodging='.$lodging->public_id.'&property='.$property->public_id)
            ->assertUnprocessable();
    }
}
