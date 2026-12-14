<?php

namespace Tests\Feature\Admin;

use App\Models\Lodging;
use App\Models\MarketplaceVerification;
use App\Models\ModerationLog;
use App\Models\PropertyOrganization;
use App\Models\User;
use App\Services\MarketplaceVerificationService;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class InPersonLodgingVerificationTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(BasePermissionsSeeder::class);
        config(['marketplace.enforce_verification' => true]);
    }

    private function url(Lodging $lodging): string
    {
        return '/api/v1/admin/marketplace/lodgings/'.$lodging->public_id.'/verify-in-person';
    }

    private function payload(): array
    {
        return ['reason' => 'I visited this lodging and confirmed its location and the host ownership.',
            'in_person_confirmed' => true, 'location_confirmed' => true];
    }

    public function test_super_admin_verifies_host_and_lodging_without_documents_then_can_approve_publication(): void
    {
        $lodging = Lodging::factory()->create();
        $staff = User::factory()->create()->assignRole('super_admin');
        $this->actingAs($staff, 'sanctum')->getJson('/api/v1/admin/marketplace/verifications?lodging='.$lodging->public_id)
            ->assertOk()->assertJsonPath('lodging_review.can_verify_in_person', true);
        $this->postJson($this->url($lodging), $this->payload())->assertOk();
        $this->assertDatabaseCount('marketplace_evidence', 0);
        $this->assertDatabaseCount('marketplace_verifications', 2);
        $this->assertSame('pending', $lodging->fresh()->status);
        $log = ModerationLog::where('action', 'lodging_verified_in_person')->sole();
        $this->assertSame($staff->id, $log->performed_by);
        $this->assertSame($this->payload()['reason'], $log->reason);
        $this->assertSame($lodging->public_id, $log->meta['lodging_id']);
        $this->assertTrue($log->meta['location_confirmed']);
        $this->postJson($this->url($lodging), $this->payload())->assertOk();
        $this->assertDatabaseCount('marketplace_verifications', 2);
        $this->assertDatabaseCount('moderation_logs', 2);
        $this->getJson('/api/v1/admin/marketplace/verifications?lodging='.$lodging->public_id)
            ->assertOk()->assertJsonPath('lodging_review.publication_ready', true)
            ->assertJsonPath('lodging_review.can_verify_in_person', false);
        $this->postJson('/api/v1/admin/lodgings/'.$lodging->public_id.'/approve')->assertOk()->assertJsonPath('data.status', 'approved');
    }

    public function test_existing_owner_statement_is_reused_but_other_lodgings_are_not_verified(): void
    {
        $lodging = Lodging::factory()->create();
        $identity = MarketplaceVerification::create(['kind' => 'identity', 'submitted_by' => $lodging->host_id,
            'status' => 'approved', 'reviewed_at' => now(), 'verification_method' => 'in_person',
            'subject_fingerprint' => app(MarketplaceVerificationService::class)->identityFingerprint($lodging->host),
            'decision_reason' => 'Existing identity statement.']);
        $other = Lodging::factory()->create(['host_id' => $lodging->host_id]);
        $staff = User::factory()->create()->assignRole('super_admin');
        $this->actingAs($staff, 'sanctum')->getJson('/api/v1/admin/marketplace/verifications?lodging='.$lodging->public_id)
            ->assertOk()->assertJsonPath('lodging_review.identity_verified', true)
            ->assertJsonPath('lodging_review.ownership_verified', false);
        $this->actingAs($staff, 'sanctum')->postJson($this->url($lodging), $this->payload())->assertOk();
        $this->assertSame('Existing identity statement.', $identity->fresh()->decision_reason);
        $this->assertSame(1, MarketplaceVerification::where('kind', 'identity')->count());
        $this->postJson('/api/v1/admin/lodgings/'.$other->public_id.'/approve')->assertUnprocessable()->assertJsonValidationErrors('verification');
        $lodging->update(['address' => 'Changed location after review']);
        $this->postJson('/api/v1/admin/lodgings/'.$lodging->public_id.'/approve')->assertUnprocessable()->assertJsonValidationErrors('verification');
    }

    public function test_only_independent_super_admins_can_use_in_person_verification(): void
    {
        $lodging = Lodging::factory()->create();
        foreach (['admin', 'host'] as $role) {
            $actor = User::factory()->create()->assignRole($role);
            $actor->givePermissionTo('admin.verify_users');
            $this->actingAs($actor, 'sanctum')->postJson($this->url($lodging), $this->payload())->assertForbidden();
            if ($role === 'admin') {
                $this->getJson('/api/v1/admin/marketplace/verifications?lodging='.$lodging->public_id)
                    ->assertOk()->assertJsonPath('lodging_review.can_verify_in_person', false);
            }
        }
        $owner = $lodging->host->assignRole('super_admin');
        $this->actingAs($owner, 'sanctum')->postJson($this->url($lodging), $this->payload())->assertForbidden();
        $this->assertDatabaseCount('marketplace_verifications', 0);
    }

    public function test_reason_and_explicit_identity_ownership_and_location_confirmation_are_required(): void
    {
        $lodging = Lodging::factory()->create();
        $this->actingAs(User::factory()->create()->assignRole('super_admin'), 'sanctum');
        foreach ([[], ['reason' => 'short'], ['reason' => str_repeat(' ', 12)],
            ['in_person_confirmed' => false], ['location_confirmed' => false]] as $overrides) {
            $payload = $overrides === [] ? [] : array_replace($this->payload(), $overrides);
            $this->postJson($this->url($lodging), $payload)->assertUnprocessable();
        }
        $this->assertDatabaseCount('marketplace_verifications', 0);
    }

    public function test_in_person_review_does_not_bypass_host_email_or_organization_checks(): void
    {
        $host = User::factory()->create(['email_verified_at' => null]);
        $lodging = Lodging::factory()->create(['host_id' => $host->id]);
        $staff = User::factory()->create()->assignRole('super_admin');
        $this->actingAs($staff, 'sanctum')->postJson($this->url($lodging), $this->payload())->assertOk();
        $this->getJson('/api/v1/admin/marketplace/verifications?lodging='.$lodging->public_id)
            ->assertOk()->assertJsonPath('lodging_review.identity_verified', true)
            ->assertJsonPath('lodging_review.ownership_verified', true)
            ->assertJsonPath('lodging_review.publication_ready', false)
            ->assertJsonPath('lodging_review.can_verify_in_person', false);
        $this->postJson('/api/v1/admin/lodgings/'.$lodging->public_id.'/approve')->assertUnprocessable()->assertJsonValidationErrors('verification');
        $host->update(['email_verified_at' => now()]);
        $organization = PropertyOrganization::create(['legal_name' => 'Example lodging organization',
            'representative_id' => $host->id]);
        $lodging->update(['property_organization_id' => $organization->id]);
        $this->postJson($this->url($lodging), $this->payload())->assertOk();
        $this->postJson('/api/v1/admin/lodgings/'.$lodging->public_id.'/approve')->assertUnprocessable()->assertJsonValidationErrors('verification');
        $organization->update(['representative_id' => $staff->id]);
        $this->postJson($this->url($lodging), $this->payload())->assertForbidden();
    }
}
