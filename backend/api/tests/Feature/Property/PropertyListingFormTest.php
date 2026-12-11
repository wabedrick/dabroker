<?php

namespace Tests\Feature\Property;

use App\Enums\PropertyStatus;
use App\Models\Property;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class PropertyListingFormTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(BasePermissionsSeeder::class);
        $owner = User::factory()->create(['preferred_role' => 'seller']);
        $owner->assignRole('seller');
        $this->actingAs($owner, 'sanctum');
    }

    private function payload(string $type = 'house', string $category = 'sale', array $details = []): array
    {
        return [
            'title' => 'Test listing', 'type' => $type, 'category' => $category,
            'price' => 100000, 'currency' => 'UGX', 'size' => 500, 'size_unit' => 'sqm',
            'city' => 'Kampala', 'country' => 'Uganda',
            'metadata' => $details + ($category === 'sale'
                ? ['tenure' => 'mailo', 'title_status' => 'available']
                : ['rent_period' => 'monthly', 'min_lease_months' => 6]),
        ];
    }

    public static function profiles(): array
    {
        return [
            'house sale' => ['house', 'sale', ['bedrooms' => 3, 'bathrooms' => 2]],
            'house rental' => ['house', 'rent', ['bedrooms' => 2, 'bathrooms' => 1]],
            'apartment' => ['apartment', 'rent', ['bedrooms' => 0, 'bathrooms' => 1, 'floor_number' => 0]],
            'land sale' => ['land', 'sale', ['land_use' => 'agricultural']],
            'land rent' => ['land', 'rent', ['land_use' => 'commercial']],
            'commercial' => ['commercial', 'sale', ['commercial_use' => 'retail']],
            'office' => ['office', 'rent', ['office_layout' => 'open_plan']],
            'studio' => ['studio', 'rent', ['bathrooms' => 1, 'floor_number' => 2]],
            'warehouse' => ['warehouse', 'sale', ['ceiling_height' => 5.5, 'loading_access' => 'truck']],
            'rental' => ['rental', 'rent', ['bedrooms' => 0, 'bathrooms' => 1]],
            'hostel' => ['hostel', 'rent', ['bathrooms' => 5, 'guest_capacity' => 40]],
            'bank direct' => ['bank_property', 'sale', ['asset_type' => 'land', 'land_use' => 'residential', 'bank_name' => 'Demo Bank', 'bank_reference' => 'DEMO-1', 'sale_method' => 'direct_sale']],
            'bank auction' => ['bank_property', 'sale', ['asset_type' => 'apartment', 'bedrooms' => 2, 'bathrooms' => 1, 'floor_number' => 4, 'bank_name' => 'Demo Bank', 'bank_reference' => 'DEMO-2', 'sale_method' => 'auction', 'auction_date' => '2027-06-01']],
        ];
    }

    #[DataProvider('profiles')]
    public function test_each_profile_can_be_saved(string $type, string $category, array $details): void
    {
        $this->postJson('/api/v1/owner/properties', $this->payload($type, $category, $details))
            ->assertCreated()->assertJsonPath('data.metadata.listing_form_version', 2)
            ->assertJsonPath('data.status', 'pending');
    }

    #[DataProvider('profiles')]
    public function test_required_profile_fields_cannot_be_omitted(string $type, string $category, array $details): void
    {
        foreach (array_keys($details) as $missing) {
            $payload = $this->payload($type, $category, $details);
            unset($payload['metadata'][$missing]);
            $this->postJson('/api/v1/owner/properties', $payload)
                ->assertUnprocessable()->assertJsonValidationErrors('metadata.'.$missing);
        }
    }

    public function test_rent_requires_minimum_lease_and_positive_price(): void
    {
        $payload = $this->payload('land', 'rent', ['land_use' => 'residential']);
        unset($payload['metadata']['rent_period'], $payload['metadata']['min_lease_months']);
        $payload['price'] = 0;
        $this->postJson('/api/v1/owner/properties', $payload)->assertUnprocessable()
            ->assertJsonValidationErrors(['price', 'metadata.min_lease_months']);
        $payload = $this->payload('land', 'rent', ['land_use' => 'residential', 'security_deposit' => -1]);
        $this->postJson('/api/v1/owner/properties', $payload)->assertUnprocessable()->assertJsonValidationErrors('metadata.security_deposit');
    }

    public function test_profile_switch_removes_hidden_details_and_preserves_contact_metadata(): void
    {
        $owner = auth()->user();
        $property = Property::factory()->for($owner, 'owner')->create([
            'type' => 'apartment', 'category' => 'rent', 'status' => PropertyStatus::Pending,
            'size' => 500, 'house_age' => 5, 'available_from' => now(),
            'metadata' => ['bedrooms' => 2, 'bathrooms' => 1, 'floor_number' => 3,
                'rent_period' => 'monthly', 'min_lease_months' => 6, 'security_deposit' => 100,
                'whatsapp' => '+256700000000', 'listing_form_version' => 2],
        ]);
        $this->patchJson('/api/v1/owner/properties/'.$property->public_id, [
            'type' => 'land', 'category' => 'sale',
            'metadata' => ['land_use' => 'residential', 'tenure' => 'freehold', 'title_status' => 'pending'],
        ])->assertOk();
        $property->refresh();
        $this->assertNull($property->house_age);
        $this->assertNull($property->available_from);
        $this->assertSame('+256700000000', $property->metadata['whatsapp']);
        foreach (['bedrooms', 'bathrooms', 'floor_number', 'rent_period', 'min_lease_months', 'security_deposit'] as $hidden) {
            $this->assertArrayNotHasKey($hidden, $property->metadata);
        }
    }

    public function test_legacy_partial_edits_work_but_classification_change_requires_details(): void
    {
        $property = Property::factory()->for(auth()->user(), 'owner')->create([
            'type' => 'house', 'category' => 'sale', 'status' => PropertyStatus::Pending, 'metadata' => [],
        ]);
        $url = '/api/v1/owner/properties/'.$property->public_id;
        $this->patchJson($url, ['title' => 'Renamed legacy property'])->assertOk();
        $this->patchJson($url, ['category' => 'rent'])->assertUnprocessable()
            ->assertJsonValidationErrors(['metadata.min_lease_months']);
    }

    public function test_new_profile_availability_toggle_stays_authorized_and_metadata_cannot_be_cleared(): void
    {
        $property = Property::factory()->for(auth()->user(), 'owner')->create([
            'type' => 'house', 'category' => 'sale', 'status' => PropertyStatus::Pending,
            'metadata' => ['bedrooms' => 3, 'bathrooms' => 2, 'tenure' => 'mailo', 'title_status' => 'available', 'listing_form_version' => 2],
        ]);
        $url = '/api/v1/owner/properties/'.$property->public_id;
        $this->patchJson($url, ['metadata' => ['bathrooms' => null]])->assertUnprocessable()->assertJsonValidationErrors('metadata.bathrooms');
        $property->update(['status' => PropertyStatus::Approved]);
        $this->patchJson($url, ['is_available' => false])->assertOk();
    }

    public function test_optional_deposit_can_be_cleared_without_losing_required_terms(): void
    {
        $property = Property::factory()->for(auth()->user(), 'owner')->create([
            'type' => 'land', 'category' => 'rent', 'status' => PropertyStatus::Pending,
            'metadata' => ['land_use' => 'residential', 'rent_period' => 'monthly',
                'min_lease_months' => 6, 'security_deposit' => 100, 'listing_form_version' => 2],
        ]);
        $this->patchJson('/api/v1/owner/properties/'.$property->public_id, [
            'metadata' => ['security_deposit' => null],
        ])->assertOk()->assertJsonPath('data.metadata.security_deposit', null)
            ->assertJsonPath('data.metadata.min_lease_months', 6);
    }

    public function test_changing_a_bank_underlying_asset_clears_building_age(): void
    {
        $property = Property::factory()->for(auth()->user(), 'owner')->create([
            'type' => 'bank_property', 'category' => 'sale', 'status' => PropertyStatus::Pending,
            'size' => 500, 'house_age' => 10,
            'metadata' => ['asset_type' => 'house', 'bedrooms' => 2, 'bathrooms' => 1,
                'bank_name' => 'Demo Bank', 'bank_reference' => 'DEMO-1', 'sale_method' => 'direct_sale',
                'tenure' => 'mailo', 'title_status' => 'available', 'listing_form_version' => 2],
        ]);
        $this->patchJson('/api/v1/owner/properties/'.$property->public_id, [
            'metadata' => ['asset_type' => 'land', 'land_use' => 'residential'],
        ])->assertOk()->assertJsonPath('data.house_age', null);
        $this->assertArrayNotHasKey('bedrooms', $property->fresh()->metadata);
    }

    public function test_monthly_rent_and_ugx_default_are_saved_when_omitted(): void
    {
        $payload = $this->payload('house', 'rent', ['bedrooms' => 2, 'bathrooms' => 1]);
        unset($payload['currency'], $payload['metadata']['rent_period'], $payload['size'], $payload['size_unit']);
        $this->postJson('/api/v1/owner/properties', $payload)->assertCreated()
            ->assertJsonPath('data.currency', 'UGX')->assertJsonPath('data.metadata.rent_period', 'monthly')
            ->assertJsonPath('data.size', null);
        $payload['metadata']['rent_period'] = 'weekly';
        $this->postJson('/api/v1/owner/properties', $payload)->assertUnprocessable()
            ->assertJsonValidationErrors('metadata.rent_period');
    }

    #[DataProvider('profiles')]
    public function test_only_land_requires_size(string $type, string $category, array $details): void
    {
        $payload = $this->payload($type, $category, $details);
        unset($payload['size'], $payload['size_unit']);
        $response = $this->postJson('/api/v1/owner/properties', $payload);
        $asset = $type === 'bank_property' ? $details['asset_type'] : $type;
        if ($asset === 'land') {
            $response->assertUnprocessable()->assertJsonValidationErrors(['size', 'size_unit']);
        } else {
            $response->assertCreated()->assertJsonPath('data.size', null);
        }
    }

    public function test_size_can_be_cleared_on_house_but_not_land(): void
    {
        foreach (['house', 'land'] as $type) {
            $property = Property::factory()->for(auth()->user(), 'owner')->create([
                'type' => $type, 'category' => 'sale', 'status' => PropertyStatus::Pending,
            ]);
            $response = $this->patchJson('/api/v1/owner/properties/'.$property->public_id, ['size' => null]);
            if ($type === 'land') {
                $response->assertUnprocessable()->assertJsonValidationErrors('size');
            } else {
                $response->assertOk()->assertJsonPath('data.size', null);
            }
        }
    }

    public function test_database_currency_default_is_ugx(): void
    {
        $attributes = Property::factory()->raw(['owner_id' => auth()->id()]);
        unset($attributes['currency']);
        $property = Property::create($attributes)->refresh();
        $this->assertSame('UGX', $property->currency);
    }

    public function test_bank_owned_land_size_cannot_be_cleared_by_partial_update(): void
    {
        $property = Property::factory()->for(auth()->user(), 'owner')->create([
            'type' => 'bank_property', 'category' => 'sale', 'status' => PropertyStatus::Pending,
            'metadata' => ['asset_type' => 'land'],
        ]);
        $this->patchJson('/api/v1/owner/properties/'.$property->public_id, ['size' => null])
            ->assertUnprocessable()->assertJsonValidationErrors('size');
    }

    public function test_invalid_bank_asset_and_listing_category_are_rejected_without_server_errors(): void
    {
        $payload = $this->payload('bank_property', 'sale', ['asset_type' => ['bad'], 'bank_name' => 'Bank', 'bank_reference' => 'demo', 'sale_method' => 'direct_sale']);
        $this->postJson('/api/v1/owner/properties', $payload)->assertUnprocessable()->assertJsonValidationErrors('metadata.asset_type');
        $payload = $this->payload('bank_property', 'rent', ['asset_type' => 'land', 'land_use' => 'residential', 'bank_name' => 'Bank', 'bank_reference' => 'demo', 'sale_method' => 'direct_sale']);
        $this->postJson('/api/v1/owner/properties', $payload)->assertUnprocessable()->assertJsonValidationErrors('category');
    }
}
