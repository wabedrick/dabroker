<?php

namespace Tests\Feature\Property;

use App\Enums\PropertyStatus;
use App\Models\Property;
use App\Models\User;
use App\Support\LandPlotArea;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class UgandaLandPlotTest extends TestCase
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

    private function payload(array $changes = []): array
    {
        return array_replace([
            'title' => 'Plot in Kampala', 'type' => 'land', 'category' => 'sale',
            'price' => 100000000, 'currency' => 'UGX', 'city' => 'Kampala', 'country' => 'Uganda',
            'size' => 450, 'size_unit' => 'sqm',
            'metadata' => ['land_use' => 'residential', 'tenure' => 'mailo', 'title_status' => 'available'],
        ], $changes);
    }

    public static function units(): array
    {
        return [['sqm', 450.0], ['sqft', 4843.75968752], ['acres', 0.11119743], ['hectares', 0.045]];
    }

    #[DataProvider('units')]
    public function test_minimum_boundary_and_stored_precision(string $unit, float $minimum): void
    {
        $this->assertSame($minimum, LandPlotArea::minimum($unit));
        $this->postJson('/api/v1/owner/properties', $this->payload(['size' => $minimum - 0.00000001, 'size_unit' => $unit]))
            ->assertUnprocessable()->assertJsonValidationErrors('size');
        $response = $this->postJson('/api/v1/owner/properties', $this->payload(['size' => $minimum, 'size_unit' => $unit]))->assertCreated();
        $property = Property::where('public_id', $response->json('data.id'))->firstOrFail();
        $this->assertSame(number_format($minimum, 8, '.', ''), $property->size);
        $this->assertGreaterThanOrEqual(450, (float) $property->size * LandPlotArea::SQM_PER_UNIT[$unit]);
    }

    public function test_scope_is_country_and_underlying_land_for_sales_and_rentals(): void
    {
        foreach (['Uganda', ' ug ', 'UGA', 'Republic of Uganda'] as $country) {
            $this->postJson('/api/v1/owner/properties', $this->payload(['size' => 449.99, 'country' => $country]))
                ->assertUnprocessable()->assertJsonValidationErrors('size');
        }
        $this->postJson('/api/v1/owner/properties', $this->payload(['size' => 1, 'country' => 'Kenya']))->assertCreated();
        $this->postJson('/api/v1/owner/properties', $this->payload(['size' => 449, 'category' => 'rent',
            'metadata' => ['land_use' => 'commercial', 'min_lease_months' => 6]]))
            ->assertUnprocessable()->assertJsonValidationErrors('size');
        $bank = $this->payload(['type' => 'bank_property', 'size' => 449,
            'metadata' => ['asset_type' => 'land', 'land_use' => 'commercial', 'bank_name' => 'Bank',
                'bank_reference' => 'DEMO', 'sale_method' => 'direct_sale', 'tenure' => 'mailo', 'title_status' => 'available']]);
        $this->postJson('/api/v1/owner/properties', $bank)->assertUnprocessable()->assertJsonValidationErrors('size');
        $bank['size'] = 450;
        $this->postJson('/api/v1/owner/properties', $bank)->assertCreated();
        $this->postJson('/api/v1/owner/properties', $this->payload(['type' => 'house', 'size' => 100,
            'metadata' => ['bedrooms' => 2, 'bathrooms' => 1, 'tenure' => 'mailo', 'title_status' => 'available']]))->assertCreated();
    }

    public function test_partial_updates_cannot_bypass_country_units_or_bank_land(): void
    {
        $property = Property::factory()->for(auth()->user(), 'owner')->create([
            'type' => 'bank_property', 'category' => 'sale', 'status' => PropertyStatus::Pending,
            'country' => 'Uganda', 'size' => 450, 'size_unit' => 'sqm', 'metadata' => ['asset_type' => 'land'],
        ]);
        $url = '/api/v1/owner/properties/'.$property->public_id;
        $this->patchJson($url, ['size' => 449])->assertUnprocessable()->assertJsonValidationErrors('size');
        $this->patchJson($url, ['size_unit' => 'sqft'])->assertUnprocessable()->assertJsonValidationErrors('size');
        $this->patchJson($url, ['title' => 'Renamed plot'])->assertOk();
        $property->update(['country' => 'Kenya', 'size' => 100]);
        $this->patchJson($url, ['country' => 'Uganda'])->assertUnprocessable()->assertJsonValidationErrors('size');
        $this->assertSame('Kenya', $property->fresh()->country);
    }

    public function test_an_older_smaller_plot_can_be_withdrawn_but_not_relisted_without_meeting_the_minimum(): void
    {
        $property = Property::factory()->for(auth()->user(), 'owner')->create([
            'type' => 'land', 'category' => 'sale', 'country' => 'Uganda',
            'size' => 100, 'size_unit' => 'sqm', 'status' => PropertyStatus::Approved, 'is_available' => true,
        ]);
        $url = '/api/v1/owner/properties/'.$property->public_id;
        $this->patchJson($url, ['is_available' => false])->assertOk()->assertJsonPath('data.is_available', false);
        $this->assertSame('100.00000000', $property->fresh()->size);
        $this->patchJson($url, ['is_available' => true])->assertUnprocessable()->assertJsonValidationErrors('size');
        $this->assertFalse($property->fresh()->is_available);
    }
}
