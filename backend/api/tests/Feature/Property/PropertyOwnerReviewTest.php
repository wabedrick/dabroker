<?php

namespace Tests\Feature\Property;

use App\Models\MarketplaceVerification;
use App\Models\Property;
use App\Models\User;
use App\Services\MarketplaceVerificationService;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Crypt;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Tests\TestCase;

class PropertyOwnerReviewTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(BasePermissionsSeeder::class);
        Storage::fake('private');
    }

    private function identity(User $owner, string $status = 'pending'): MarketplaceVerification
    {
        $case = MarketplaceVerification::create([
            'submitted_by' => $owner->id, 'kind' => 'identity', 'status' => $status,
            'subject_fingerprint' => app(MarketplaceVerificationService::class)->identityFingerprint($owner),
        ]);
        $path = 'private-test/'.Str::uuid();
        Storage::disk('private')->put($path, Crypt::encryptString(UploadedFile::fake()->image('identity.png')->get()));
        $case->evidence()->create(['disk' => 'private', 'path' => $path, 'content_type' => 'image/png']);

        return $case;
    }

    private function url(Property $property): string
    {
        return '/api/v1/admin/marketplace/verifications?property='.$property->public_id;
    }

    public function test_both_staff_roles_find_the_exact_owner_and_can_approve_an_under_review_case(): void
    {
        foreach (['admin', 'super_admin'] as $role) {
            $owner = User::factory()->create()->assignRole('seller');
            $property = Property::factory()->create(['owner_id' => $owner->id, 'status' => 'pending']);
            $this->identity($owner, 'rejected');
            $case = $this->identity($owner, 'under_review');
            $other = User::factory()->create();
            // Other applicants and stale queue filters must not obscure this owner.
            for ($index = 0; $index < 21; $index++) {
                MarketplaceVerification::create(['submitted_by' => $other->id, 'kind' => 'identity']);
            }
            $reviewer = User::factory()->create()->assignRole($role);
            $response = $this->actingAs($reviewer, 'sanctum')->getJson($this->url($property).'&status=pending&kind=ownership')
                ->assertOk()->assertJsonCount(1, 'data')->assertJsonPath('data.0.id', $case->public_id)
                ->assertJsonPath('data.0.status', 'under_review')
                ->assertJsonPath('owner_review.owner.name', $owner->name)
                ->assertJsonPath('owner_review.owner.email', $owner->email)
                ->assertJsonPath('owner_review.property.public_id', $property->public_id)
                ->assertJsonPath('owner_review.can_review', true)
                ->assertJsonPath('owner_review.review_blocker', null)
                ->assertJsonMissingPath('data.0.documents.0.path')->assertJsonMissingPath('owner_review.owner.password');
            $this->assertStringContainsString('no-store', $response->headers->get('Cache-Control'));
            $document = $response->json('data.0.documents.0');
            $this->get('/api/v1/admin/marketplace/verifications/'.$case->public_id.'/documents/'.$document)->assertOk();
            $this->patchJson('/api/v1/admin/marketplace/verifications/'.$case->public_id, ['status' => 'approved'])->assertOk();
            $this->getJson($this->url($property))->assertOk()->assertJsonPath('owner_review.owner_verified', true)
                ->assertJsonPath('owner_review.can_review', false);
            $this->assertSame('approved', $property->fresh()->status->value);
        }
    }

    public function test_owner_details_are_available_even_without_a_submission(): void
    {
        $property = Property::factory()->create(['status' => 'pending']);
        $staff = User::factory()->create()->assignRole('super_admin');
        $this->actingAs($staff, 'sanctum')->getJson($this->url($property))->assertOk()
            ->assertJsonCount(0, 'data')->assertJsonPath('owner_review.owner.id', $property->owner_id)
            ->assertJsonPath('owner_review.can_review', false);
    }

    public function test_only_the_latest_submission_is_shown_and_stale_or_missing_evidence_is_not_actionable(): void
    {
        $property = Property::factory()->create();
        $owner = $property->owner;
        $this->identity($owner);
        $case = $this->identity($owner, 'rejected');
        $staff = User::factory()->create()->assignRole('admin');
        $this->actingAs($staff, 'sanctum')->getJson($this->url($property))->assertOk()
            ->assertJsonCount(1, 'data')->assertJsonPath('data.0.id', $case->public_id)
            ->assertJsonPath('owner_review.can_review', false);
        $case->update(['status' => 'pending', 'subject_fingerprint' => 'old-identity']);
        $this->getJson($this->url($property))->assertJsonPath('owner_review.can_review', false);
        $case->update(['subject_fingerprint' => app(MarketplaceVerificationService::class)->identityFingerprint($owner),
            'created_at' => MarketplaceVerification::evidenceRetentionCutoff()->subDay()]);
        $this->getJson($this->url($property))->assertJsonPath('owner_review.can_review', false)->assertJsonCount(0, 'data.0.documents');
        $case->update(['created_at' => now()]);
        $case->evidence()->delete();
        $this->getJson($this->url($property))->assertJsonPath('owner_review.can_review', false);
    }

    public function test_staff_cannot_self_verify_and_ordinary_accounts_cannot_read_the_owner_context(): void
    {
        $staff = User::factory()->create()->assignRole('super_admin');
        $property = Property::factory()->create(['owner_id' => $staff->id]);
        $case = $this->identity($staff);
        $this->actingAs($staff, 'sanctum')->getJson($this->url($property))->assertOk()
            ->assertJsonPath('owner_review.can_review', false);
        $this->patchJson('/api/v1/admin/marketplace/verifications/'.$case->public_id, ['status' => 'approved'])->assertForbidden();
        $ordinary = User::factory()->create()->assignRole('seller');
        $ordinary->givePermissionTo('admin.verify_users');
        $this->actingAs($ordinary, 'sanctum')->getJson($this->url($property))->assertForbidden();
        $this->actingAs($staff, 'sanctum')->getJson('/api/v1/admin/marketplace/verifications?property='.Str::uuid())->assertNotFound();
    }
}
