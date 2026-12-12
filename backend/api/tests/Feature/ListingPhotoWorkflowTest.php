<?php

namespace Tests\Feature;

use App\Models\Lodging;
use App\Models\Property;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Tests\TestCase;

class ListingPhotoWorkflowTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(BasePermissionsSeeder::class);
        Storage::fake('public');
    }

    private function owner(): User
    {
        $owner = User::factory()->create(['preferred_role' => 'seller']);
        $owner->assignRole('seller');

        return $owner;
    }

    public function test_create_retries_reuse_public_id_without_resetting_the_listing(): void
    {
        $owner = $this->owner();
        $this->actingAs($owner, 'sanctum');
        $targets = [
            ['/api/v1/owner/properties', Property::class, ['title' => 'Plot', 'type' => 'land', 'category' => 'sale',
                'price' => 100000, 'currency' => 'UGX', 'size' => 500, 'size_unit' => 'sqm', 'city' => 'Kampala', 'country' => 'Uganda',
                'metadata' => ['land_use' => 'residential', 'tenure' => 'mailo', 'title_status' => 'available']]],
            ['/api/v1/host/lodgings', Lodging::class, ['title' => 'Stay', 'type' => 'lodge', 'price_per_night' => 50000, 'currency' => 'UGX',
                'max_guests' => 2, 'total_rooms' => 1, 'description' => 'Garden stay', 'city' => 'Kampala', 'country' => 'Uganda']],
        ];
        foreach ($targets as [$path, $model, $data]) {
            $key = (string) Str::uuid();
            $data['client_request_id'] = $key;
            $this->postJson($path, $data)->assertCreated()->assertJsonPath('data.id', $key);
            $this->postJson($path, $data)->assertCreated()->assertJsonPath('data.id', $key);
            $this->assertSame(1, $model::where('public_id', $key)->count());
            try {
                app(\App\Services\ListingCreation::class)->once($owner, $model, $model === Property::class ? 'owner_id' : 'host_id', $key,
                    fn () => throw new \RuntimeException('A replay must not create another listing.'), 999);
                $this->fail('A retry cannot change the saved listing account.');
            } catch (\Illuminate\Validation\ValidationException $error) {
                $this->assertArrayHasKey('organization', $error->errors());
            }
            $this->actingAs($this->owner(), 'sanctum')->postJson($path, $data)->assertStatus(409);
            $this->actingAs($owner, 'sanctum');
            $model::where('public_id', $key)->firstOrFail()->delete();
            $this->postJson($path, $data)->assertStatus(409);
            $this->assertSame(1, $model::withTrashed()->where('public_id', $key)->count());
        }
    }

    public function test_upload_replay_ordering_and_delete_are_scoped_to_the_owner_and_gallery(): void
    {
        $owner = $this->owner();
        $property = Property::factory()->for($owner, 'owner')->create(['status' => \App\Enums\PropertyStatus::Pending]);
        $lodging = Lodging::factory()->create(['host_id' => $owner->id]);
        foreach ([[$property, '/api/v1/owner/properties'], [$lodging, '/api/v1/host/lodgings']] as [$listing, $base]) {
            $this->actingAs($owner, 'sanctum');
            $path = "$base/{$listing->public_id}/media";
            $key = (string) Str::uuid();
            $first = $this->postJson($path, ['file' => UploadedFile::fake()->image('one.jpg', 16, 8), 'upload_id' => $key])
                ->assertCreated()->json('data.id');
            $this->postJson($path, ['file' => UploadedFile::fake()->image('retry.jpg', 16, 8), 'upload_id' => $key])
                ->assertCreated()->assertJsonPath('data.id', $first);
            $second = $this->postJson($path, ['file' => UploadedFile::fake()->image('two.jpg', 16, 8), 'upload_id' => (string) Str::uuid()])
                ->assertCreated()->json('data.id');
            $this->assertCount(2, $listing->fresh()->getMedia('gallery'));
            $this->putJson("$path/order", ['ids' => [$second, $first]])->assertOk();
            $this->assertSame([$second, $first], $listing->fresh()->getMedia('gallery')->pluck('uuid')->all());
            $this->putJson("$path/order", ['ids' => [$first]])->assertUnprocessable();
            $this->putJson("$path/order", ['ids' => [$first, $first]])->assertUnprocessable();
            $this->putJson("$path/order", ['ids' => ['first' => $first, 'second' => $second]])->assertUnprocessable();
            $this->putJson("$path/order", ['ids' => [$first, (string) Str::uuid()]])->assertUnprocessable();
            $this->postJson($path, ['file' => UploadedFile::fake()->image('photo.jpg'), 'upload_id' => 'invalid'])->assertUnprocessable();
            $this->actingAs($this->owner(), 'sanctum');
            $this->putJson("$path/order", ['ids' => [$first, $second]])->assertForbidden();
            $this->deleteJson("$path/$first")->assertForbidden();
            $this->postJson($path, ['file' => UploadedFile::fake()->image('photo.jpg'), 'upload_id' => $key])->assertForbidden();
            $this->actingAs($owner, 'sanctum');
            $this->deleteJson("$path/$first")->assertOk();
            $this->deleteJson("$path/$first")->assertOk();
            $this->assertSame([$second], $listing->fresh()->getMedia('gallery')->pluck('uuid')->all());
        }
    }

    public function test_capabilities_are_explicit(): void
    {
        $this->getJson('/api/v1/photo-capabilities')->assertOk()->assertJson(['ordering' => true, 'resumable_uploads' => true]);
    }
}
