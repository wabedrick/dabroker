<?php

namespace Tests\Feature;

use App\Models\Lodging;
use App\Models\MarketplaceVerification;
use App\Models\Property;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Database\Seeders\UgandaMarketplaceSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class MarketplaceEvidenceRequirementTest extends TestCase
{
    use RefreshDatabase;

    public function test_nearby_coordinates_flag_a_listing_without_an_address_for_manual_review(): void
    {
        $this->seed(BasePermissionsSeeder::class);
        $reviewer = User::factory()->create();
        $reviewer->givePermissionTo('admin.verify_users');
        $reviewer->assignRole(\Spatie\Permission\Models\Role::findOrCreate('admin', 'web'));
        $listing = Property::factory()->create(['country' => 'Uganda', 'address' => null, 'latitude' => 0.3, 'longitude' => 32.5]);
        $match = Property::factory()->create(['country' => 'Uganda', 'latitude' => 0.3001, 'longitude' => 32.5001]);
        MarketplaceVerification::create(['kind' => 'ownership', 'submitted_by' => $listing->owner_id, 'property_id' => $listing->id]);
        $this->actingAs($reviewer)->getJson('/api/v1/admin/marketplace/verifications')
            ->assertOk()->assertJsonPath('data.0.possible_duplicates.0.public_id', $match->public_id);
    }

    public function test_lodging_review_flags_matching_addresses_without_disclosing_other_host_details(): void
    {
        $this->seed(BasePermissionsSeeder::class);
        $admin = User::factory()->create();
        $admin->givePermissionTo('admin.verify_users');
        $admin->assignRole(\Spatie\Permission\Models\Role::findOrCreate('admin', 'web'));
        $address = ['country' => 'Uganda', 'city' => 'Kampala', 'address' => 'Lake Road'];
        $lodging = Lodging::factory()->create($address);
        $match = Lodging::factory()->create([...$address, 'address' => ' LAKE ROAD ']);
        Lodging::factory()->create([...$address, 'country' => 'Kenya']);
        MarketplaceVerification::create(['kind' => 'ownership', 'lodging_id' => $lodging->id, 'submitted_by' => $lodging->host_id]);
        $this->actingAs($admin)->getJson('/api/v1/admin/marketplace/verifications')
            ->assertOk()->assertJsonCount(1, 'data.0.possible_duplicates')
            ->assertJsonPath('data.0.possible_duplicates.0', $match->only(['public_id', 'title']));
    }

    public function test_country_and_listing_rules_are_scoped_audited_and_enforced_on_upload(): void
    {
        $this->seed([BasePermissionsSeeder::class, UgandaMarketplaceSeeder::class]);
        Storage::fake('private');
        $owner = User::factory()->create();
        $admin = User::factory()->create();
        $admin->givePermissionTo('admin.manage_settings');
        $admin->assignRole(\Spatie\Permission\Models\Role::findOrCreate('admin', 'web'));
        $listing = Property::factory()->create(['owner_id' => $owner->id, 'type' => 'land', 'country' => 'Uganda']);
        $configure = '/api/v1/admin/marketplace/countries/UG/ownership-requirements';
        $lookup = "/api/v1/marketplace/ownership-requirements/property/{$listing->public_id}";
        $rule = ['kind' => 'property', 'listing_type' => '*', 'minimum_documents' => 2, 'instructions' => 'Supply a location record and supporting ownership evidence.'];
        $this->actingAs($owner)->putJson($configure, $rule)->assertForbidden();
        $this->getJson($lookup)->assertOk()->assertJsonPath('data.minimum_documents', 1);
        $this->actingAs($admin)->putJson($configure, $rule)->assertOk();
        $this->putJson($configure, [...$rule, 'accepted_evidence' => ['Registered title', 'Customary ownership statement']])->assertOk();
        $this->getJson($lookup)->assertNotFound();
        $this->actingAs($owner)->getJson($lookup)->assertJsonPath('data.minimum_documents', 2)
            ->assertJsonPath('data.accepted_evidence', ['Registered title', 'Customary ownership statement']);
        $this->actingAs($admin)->putJson($configure, [...$rule, 'listing_type' => 'land', 'minimum_documents' => 3])->assertOk();
        $this->putJson($configure, [...$rule, 'minimum_documents' => 5])->assertUnprocessable();
        $this->assertDatabaseCount('moderation_logs', 3);
        $this->actingAs($owner)->getJson($lookup)->assertJsonPath('data.minimum_documents', 3);
        $payload = ['kind' => 'property', 'subject' => $listing->public_id, 'consent' => true];
        $document = fn () => UploadedFile::fake()->createWithContent('example.pdf', "%PDF-1.4\nexample");
        $this->postJson('/api/v1/marketplace/verifications', [...$payload, 'documents' => [$document(), $document()]])
            ->assertUnprocessable()->assertJsonValidationErrors('documents');
        $this->assertDatabaseCount('marketplace_evidence', 0);
        $this->postJson('/api/v1/marketplace/verifications', [...$payload, 'documents' => [$document(), $document(), $document()]])
            ->assertCreated()->assertJsonPath('data.status', 'pending');
        $listing->update(['country' => 'Kenya']);
        $this->getJson($lookup)->assertJsonPath('data.minimum_documents', 1);
    }
}
