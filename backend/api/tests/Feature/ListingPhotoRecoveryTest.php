<?php

namespace Tests\Feature;

use App\Models\Lodging;
use App\Models\LodgingRoom;
use App\Models\Property;
use App\Models\Room;
use App\Services\ListingPhotoStorage;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Spatie\MediaLibrary\MediaCollections\Models\Media;
use Tests\TestCase;

class ListingPhotoRecoveryTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        Storage::fake('public');
        Storage::fake('private');
        config(['photos.disk' => 'public', 'media-library.disk_name' => 'private']);
    }

    private function privatePhoto(): Media
    {
        config(['photos.disk' => 'private']);
        $media = Property::factory()->create()->addMedia(UploadedFile::fake()->image('cover.png', 16, 8))->toMediaCollection('gallery');
        config(['photos.disk' => 'public']);

        return $media->fresh();
    }

    public function test_all_listing_collections_use_the_public_photo_disk_while_evidence_stays_private(): void
    {
        foreach ([new Property, new Lodging, new Room, new LodgingRoom] as $model) {
            $this->assertSame('public', $model->getRegisteredMediaCollections()->firstWhere('name', 'gallery')->diskName);
        }
        Storage::disk('private')->put('identity-proof.encrypted', 'private evidence');
        $property = Property::factory()->create();
        $media = app(ListingPhotoStorage::class)->store($property, UploadedFile::fake()->image('cover.png', 16, 8));
        $this->assertSame('public', $media->disk);
        Storage::disk('public')->assertExists($media->getPathRelativeToRoot());
        Storage::disk('private')->assertExists('identity-proof.encrypted');
    }

    public function test_recovery_is_previewable_keeps_originals_and_preserves_photo_identity(): void
    {
        $photo = $this->privatePhoto();
        $key = $photo->getPathRelativeToRoot();
        $bytes = Storage::disk('private')->get($key);
        $this->artisan('media:recover-listing-photos', ['--id' => [$photo->id], '--dry-run' => true])->assertSuccessful();
        Storage::disk('public')->assertMissing($key);
        $this->assertSame('private', $photo->fresh()->disk);
        $this->artisan('media:recover-listing-photos', ['--id' => [$photo->id]])->assertSuccessful();
        $this->assertSame('public', $photo->fresh()->disk);
        $this->assertSame($bytes, Storage::disk('public')->get($key));
        $this->assertSame($bytes, Storage::disk('private')->get($key));
        $this->assertSame($photo->uuid, $photo->fresh()->uuid);
        $this->artisan('media:recover-listing-photos')->assertSuccessful();
        $this->assertDatabaseCount('media', 1);
    }

    public function test_private_non_gallery_media_is_never_published(): void
    {
        $property = Property::factory()->create();
        $evidence = $property->addMedia(UploadedFile::fake()->image('private-id.png', 16, 8))->toMediaCollection('identity-documents', 'private');
        Storage::disk('private')->put('identity-evidence.encrypted', 'secret');
        $this->artisan('media:recover-listing-photos')->assertSuccessful();
        $this->assertSame('private', $evidence->fresh()->disk);
        Storage::disk('public')->assertMissing($evidence->getPathRelativeToRoot());
        Storage::disk('private')->assertExists('identity-evidence.encrypted');
    }

    public function test_missing_source_and_conflicting_destination_do_not_repoint_or_overwrite_photos(): void
    {
        $photo = $this->privatePhoto();
        $key = $photo->getPathRelativeToRoot();
        Storage::disk('public')->put($key, 'existing different file');
        $this->artisan('media:recover-listing-photos', ['--id' => [$photo->id]])->assertFailed();
        $this->assertSame('private', $photo->fresh()->disk);
        $this->assertSame('existing different file', Storage::disk('public')->get($key));
        $missing = $this->privatePhoto();
        Storage::disk('private')->delete($missing->getPathRelativeToRoot());
        $this->artisan('media:recover-listing-photos', ['--id' => [$missing->id]])->assertFailed();
        $this->assertSame('private', $missing->fresh()->disk);
    }
}
