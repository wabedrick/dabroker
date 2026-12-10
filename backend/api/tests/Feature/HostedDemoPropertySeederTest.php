<?php

namespace Tests\Feature;

use App\Models\Property;
use App\Models\User;
use Database\Seeders\HostedDemoPropertySeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class HostedDemoPropertySeederTest extends TestCase
{
    use RefreshDatabase;

    private bool $failPhotos = false;

    private const PHOTO = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aN1cAAAAASUVORK5CYII=';

    protected function setUp(): void
    {
        parent::setUp();
        Storage::fake('public');
        Http::preventStrayRequests();
        $photo = base64_decode(self::PHOTO);
        Http::fake(['images.unsplash.com/*' => fn () => $this->failPhotos
            ? Http::response('', 503)
            : Http::response($photo, 200, ['Content-Type' => 'image/png'])]);
    }

    public function test_seeded_properties_have_photos_and_are_visible_in_public_browse(): void
    {
        $this->seed(HostedDemoPropertySeeder::class);
        $this->assertDatabaseCount('properties', 3);
        $this->assertDatabaseCount('users', 1);
        $owner = User::where('email', 'hosted.demo@example.com')->firstOrFail();
        $this->assertNull($owner->email_verified_at);
        $this->assertSame('pending', $owner->status);
        $this->assertFalse($owner->roles()->exists());
        foreach (Property::all() as $property) {
            $this->assertTrue($property->metadata['is_demo']);
            $this->assertSame('UGX', $property->currency);
            $this->assertNull($property->verified_at);
            $media = $property->getFirstMedia('gallery');
            $this->assertNotNull($media);
            $this->assertSame('public', $media->disk);
            Storage::disk('public')->assertExists($media->getPathRelativeToRoot());
        }
        $response = $this->getJson('/api/v1/properties?country=Uganda')->assertOk()->assertJsonCount(3, 'data');
        foreach ($response->json('data') as $property) {
            $this->assertStringStartsWith('DEMO:', $property['title']);
            $this->assertNotEmpty($property['gallery']);
        }
    }

    public function test_reruns_preserve_existing_data_and_do_not_duplicate_or_republish(): void
    {
        $real = Property::factory()->create(['title' => 'Existing listing']);
        $realAttributes = $real->fresh()->getAttributes();
        $this->seed(HostedDemoPropertySeeder::class);
        $ids = Property::pluck('public_id')->all();
        $owner = User::where('email', 'hosted.demo@example.com')->firstOrFail();
        $ownerAttributes = $owner->getAttributes();
        $deleted = Property::where('slug', 'hosted-demo-jinja-plot')->firstOrFail();
        $deleted->delete();
        $hidden = Property::where('slug', 'hosted-demo-kampala-apartment')->firstOrFail();
        $hidden->update(['is_available' => false, 'title' => 'DEMO: Administrator edited']);

        $this->seed(HostedDemoPropertySeeder::class);
        $this->assertEqualsCanonicalizing($ids, Property::withTrashed()->pluck('public_id')->all());
        $this->assertSame($realAttributes, $real->fresh()->getAttributes());
        $this->assertSame($ownerAttributes, $owner->fresh()->getAttributes());
        $this->assertTrue($deleted->fresh()->trashed());
        $this->assertFalse($hidden->fresh()->is_available);
        $this->assertSame('DEMO: Administrator edited', $hidden->fresh()->title);
        $this->assertDatabaseCount('media', 3);
        Http::assertSentCount(3);
    }

    public function test_failed_photo_download_keeps_listings_and_can_be_retried(): void
    {
        $this->failPhotos = true;
        $this->seed(HostedDemoPropertySeeder::class);
        $this->assertDatabaseCount('properties', 3);
        $this->assertDatabaseCount('media', 0);
        $this->failPhotos = false;
        $this->seed(HostedDemoPropertySeeder::class);
        $this->assertDatabaseCount('properties', 3);
        $this->assertDatabaseCount('media', 3);
    }

    public function test_a_conflicting_owner_is_not_modified(): void
    {
        $user = User::factory()->create(['email' => 'hosted.demo@example.com', 'metadata' => []]);
        $original = $user->fresh()->getAttributes();
        try {
            $this->seed(HostedDemoPropertySeeder::class);
            $this->fail('The conflicting account must stop seeding.');
        } catch (\RuntimeException $error) {
            $this->assertStringContainsString('already used', $error->getMessage());
        }
        $this->assertSame($original, $user->fresh()->getAttributes());
        $this->assertDatabaseCount('properties', 0);
        Http::assertNothingSent();
    }
}
