<?php

namespace Tests\Feature;

use App\Models\Lodging;
use App\Models\MarketplaceVerification;
use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Models\User;
use App\Services\MarketplaceVerificationService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class MarketplacePublicTrustTest extends TestCase
{
    use RefreshDatabase;

    public function test_public_identity_organization_and_listing_evidence_are_independent_and_expire(): void
    {
        config(['marketplace.valid_days' => 30]);
        $manager = User::factory()->create();
        $org = PropertyOrganization::create(['representative_id' => $manager->id, 'legal_name' => 'Example Owners Ltd']);
        $property = Property::factory()->create(['owner_id' => $manager->id, 'property_organization_id' => $org->id,
            'status' => 'approved', 'is_available' => true, 'verified_at' => now()]);
        $url = "/api/v1/properties/{$property->public_id}";
        $this->getJson($url)->assertOk()->assertJsonPath('data.verified_at', null)
            ->assertJsonPath('data.identity_checks.identity_verified', false);

        $service = app(MarketplaceVerificationService::class);
        $attributes = ['submitted_by' => $manager->id, 'status' => 'approved', 'reviewed_at' => now()];
        MarketplaceVerification::create([...$attributes, 'kind' => 'identity', 'subject_fingerprint' => $service->identityFingerprint($manager)]);
        MarketplaceVerification::create([...$attributes, 'kind' => 'organization', 'organization_id' => $org->id]);
        $this->getJson($url)->assertJsonPath('data.identity_checks.identity_verified', true)
            ->assertJsonPath('data.identity_checks.organization_verified', true)
            ->assertJsonPath('data.ownership_evidence_reviewed', false);
        MarketplaceVerification::create([...$attributes, 'kind' => 'ownership', 'property_id' => $property->id,
            'subject_fingerprint' => $service->listingFingerprint($property->fresh())]);
        $this->getJson($url)->assertJsonPath('data.ownership_evidence_reviewed', true)->assertJsonMissingPath('data.documents');
        $this->travel(30)->days();
        $this->getJson($url)->assertJsonPath('data.identity_checks.identity_verified', false)
            ->assertJsonPath('data.identity_checks.organization_verified', false)->assertJsonPath('data.ownership_evidence_reviewed', false);
    }

    public function test_lodging_responses_expose_public_host_fields_and_remove_superseded_review(): void
    {
        $host = User::factory()->create();
        $lodging = Lodging::factory()->create(['host_id' => $host->id, 'status' => 'approved', 'is_available' => true]);
        $attributes = ['submitted_by' => $host->id, 'kind' => 'ownership', 'lodging_id' => $lodging->id,
            'subject_fingerprint' => app(MarketplaceVerificationService::class)->listingFingerprint($lodging->fresh())];
        MarketplaceVerification::create([...$attributes, 'status' => 'approved', 'reviewed_at' => now()]);
        $url = "/api/v1/lodgings/{$lodging->public_id}";
        $this->getJson($url)->assertOk()->assertJsonPath('data.ownership_evidence_reviewed', true)
            ->assertJsonPath('data.host.is_superhost', false)->assertJsonMissingPath('data.host.email')
            ->assertJsonMissingPath('data.host.phone')->assertJsonMissingPath('data.host.permissions');
        MarketplaceVerification::create([...$attributes, 'status' => 'rejected']);
        $this->getJson($url)->assertJsonPath('data.ownership_evidence_reviewed', false);
    }
}
