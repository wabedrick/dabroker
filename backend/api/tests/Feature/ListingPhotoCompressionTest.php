<?php

namespace Tests\Feature;

use App\Enums\PropertyStatus;
use App\Models\Lodging;
use App\Models\Property;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class ListingPhotoCompressionTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(BasePermissionsSeeder::class);
        Storage::fake('public');
    }

    public function test_all_listing_and_room_uploads_store_one_resized_webp_without_the_original(): void
    {
        $owner = User::factory()->create(['preferred_role' => 'seller']);
        $owner->assignRole('seller');
        $property = Property::factory()->for($owner, 'owner')->create(['status' => PropertyStatus::Pending]);
        $lodging = Lodging::factory()->create(['host_id' => $owner->id]);
        $room = $property->rooms()->create(['name' => 'Bedroom', 'price' => 100000, 'currency' => 'UGX']);
        $lodgingRoom = $lodging->rooms()->create(['name' => 'Double', 'price' => 100000, 'currency' => 'UGX', 'capacity' => 2, 'quantity' => 1]);
        $targets = [
            [$property, "/api/v1/owner/properties/{$property->public_id}/media", 201],
            [$room, "/api/v1/owner/properties/{$property->public_id}/rooms/{$room->public_id}/media", 201],
            [$lodging, "/api/v1/host/lodgings/{$lodging->public_id}/media", 201],
            [$lodgingRoom, "/api/v1/host/lodgings/{$lodging->public_id}/rooms/{$lodgingRoom->public_id}/media", 200],
        ];
        foreach ($targets as [$model, $url, $status]) {
            $upload = UploadedFile::fake()->image('original.jpg', 2400, 1200);
            $originalBytes = filesize($upload->getRealPath());
            $this->actingAs($owner, 'sanctum')->postJson($url, ['file' => $upload, 'caption' => 'Garden view'])->assertStatus($status);
            $media = $model->fresh()->getMedia('gallery')->sole();
            $this->assertSame('image/webp', $media->mime_type);
            $this->assertSame([1920, 960], array_slice(getimagesize($media->getPath()), 0, 2));
            $this->assertLessThan($originalBytes, $media->size);
            $this->assertSame('Garden view', $media->getCustomProperty('caption'));
            $this->assertSame($media->size, $media->getCustomProperty('photo_optimization.stored_bytes'));
            $this->assertCount(1, Storage::disk('public')->allFiles((string) $media->id));
        }
        $this->assertCount(4, Storage::disk('public')->allFiles());
    }

    public function test_small_photos_are_not_upscaled_or_made_larger(): void
    {
        $host = User::factory()->create();
        $lodging = Lodging::factory()->create(['host_id' => $host->id]);
        $upload = UploadedFile::fake()->image('small.png', 16, 8);
        $originalBytes = filesize($upload->getRealPath());
        $this->actingAs($host, 'sanctum')->postJson("/api/v1/host/lodgings/{$lodging->public_id}/media", ['file' => $upload])->assertCreated();
        $media = $lodging->fresh()->getMedia('gallery')->sole();
        $this->assertSame([16, 8], array_slice(getimagesize($media->getPath()), 0, 2));
        $this->assertLessThanOrEqual($originalBytes, $media->size);
    }

    public function test_oversized_dimensions_return_validation_errors_without_storing_a_file(): void
    {
        config(['photos.max_input_pixels' => 100]);
        $host = User::factory()->create();
        $lodging = Lodging::factory()->create(['host_id' => $host->id]);
        $this->actingAs($host, 'sanctum')->postJson("/api/v1/host/lodgings/{$lodging->public_id}/media", [
            'file' => UploadedFile::fake()->image('oversized.png', 20, 20),
        ])->assertUnprocessable()->assertJsonValidationErrors('file');
        $this->assertDatabaseCount('media', 0);
        $this->assertEmpty(Storage::disk('public')->allFiles());
    }

    public function test_non_images_cannot_be_stored_as_photos(): void
    {
        $host = User::factory()->create();
        $lodging = Lodging::factory()->create(['host_id' => $host->id]);
        $this->actingAs($host, 'sanctum')->postJson("/api/v1/host/lodgings/{$lodging->public_id}/media", [
            'file' => UploadedFile::fake()->createWithContent('fake.jpg', 'This is not an image.'),
        ])->assertUnprocessable()->assertJsonValidationErrors('file');
        $this->assertDatabaseCount('media', 0);
        $this->assertEmpty(Storage::disk('public')->allFiles());
    }

    public function test_damaged_images_with_valid_headers_are_rejected_before_storage(): void
    {
        $host = User::factory()->create();
        $lodging = Lodging::factory()->create(['host_id' => $host->id]);
        // This has a readable PNG header but invalid image data.
        $damaged = base64_decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aZfkAAAAASUVORK5CYII=');
        $this->actingAs($host, 'sanctum')->postJson("/api/v1/host/lodgings/{$lodging->public_id}/media", [
            'file' => UploadedFile::fake()->createWithContent('damaged.png', $damaged),
        ])->assertUnprocessable()->assertJsonValidationErrors('file');
        $this->assertDatabaseCount('media', 0);
        $this->assertEmpty(Storage::disk('public')->allFiles());
    }
}
