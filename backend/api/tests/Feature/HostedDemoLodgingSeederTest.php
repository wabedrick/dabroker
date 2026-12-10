<?php

namespace Tests\Feature;

use App\Models\Lodging;
use App\Models\User;
use Database\Seeders\HostedDemoLodgingSeeder;
use Database\Seeders\HostedDemoPropertySeeder;
use Illuminate\Database\QueryException;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class HostedDemoLodgingSeederTest extends TestCase
{
    use RefreshDatabase;

    private bool $failPhotos = false;

    private const PHOTO = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aN1cAAAAASUVORK5CYII=';

    protected function setUp(): void
    {
        parent::setUp();
        Storage::fake('public');
        Http::preventStrayRequests();
        Http::fake(['images.unsplash.com/*' => fn () => $this->failPhotos
            ? Http::response('', 503)
            : Http::response(base64_decode(self::PHOTO), 200, ['Content-Type' => 'image/png'])]);
    }

    public function test_lodgings_rooms_and_photos_are_visible_in_browse_and_details(): void
    {
        $this->seed(HostedDemoLodgingSeeder::class);
        $this->assertDatabaseCount('lodgings', 3);
        $this->assertDatabaseCount('lodging_rooms', 3);
        $this->assertDatabaseCount('media', 6);
        $host = User::where('email', 'hosted.lodging.demo@example.com')->firstOrFail();
        $this->assertSame('pending', $host->status);
        $this->assertNull($host->email_verified_at);
        $this->assertFalse($host->roles()->exists());
        $this->getJson('/api/v1/lodgings')->assertOk()->assertJsonCount(3, 'data');

        foreach (Lodging::all() as $lodging) {
            $this->assertTrue($lodging->metadata['is_demo']);
            $detail = $this->getJson('/api/v1/lodgings/'.$lodging->public_id)->assertOk();
            $detail->assertJsonPath('data.currency', 'UGX')
                ->assertJsonPath('data.rules', ['No smoking'])
                ->assertJsonPath('data.verified_at', null)->assertJsonPath('data.host.is_superhost', false)
                ->assertJsonCount(1, 'data.rooms')->assertJsonCount(1, 'data.media')
                ->assertJsonCount(1, 'data.rooms.0.media');
            $room = $lodging->rooms()->sole();
            $this->assertSame((int) $lodging->total_rooms, $room->quantity);
            $this->assertSame($lodging->max_guests, $room->capacity);
            $this->assertSame($lodging->price_per_night, $room->price);
            $this->assertSame('UGX', $room->currency);
            foreach ([$lodging, $room] as $model) {
                $photo = $model->getFirstMedia('gallery');
                $this->assertSame('public', $photo->disk);
                Storage::disk('public')->assertExists($photo->getPathRelativeToRoot());
            }
            $start = now()->addDays(10)->toDateString();
            $end = now()->addDays(12)->toDateString();
            $this->getJson('/api/v1/lodgings/'.$lodging->public_id."/availability?check_in={$start}&check_out={$end}")
                ->assertOk()->assertJsonPath('available_rooms', (int) $lodging->total_rooms);
        }
        $this->getJson('/api/v1/lodgings?type=bnb&city=Jinja')->assertOk()->assertJsonCount(1, 'data');
    }

    public function test_existing_demo_hostel_and_rooms_are_preserved_when_bnb_is_added(): void
    {
        $host = User::factory()->create(['email' => 'hosted.lodging.demo@example.com',
            'metadata' => ['seed_source' => 'hosted-lodging-demo-v1']]);
        $legacy = Lodging::factory()->create(['host_id' => $host->id,
            'slug' => 'hosted-demo-jinja-hostel', 'type' => 'hostel', 'status' => 'approved',
            'is_available' => true, 'metadata' => ['seed_source' => 'hosted-lodging-demo-v1']]);
        $room = $legacy->rooms()->create(['public_id' => '1b0e0003-2180-4ce6-8e76-27ba54ee0003',
            'name' => 'Original room', 'price' => 80000, 'currency' => 'UGX', 'capacity' => 4, 'quantity' => 4]);
        $this->seed(HostedDemoLodgingSeeder::class);
        $this->assertDatabaseCount('lodgings', 4);
        $this->assertDatabaseHas('lodgings', ['id' => $legacy->id, 'type' => 'hostel', 'deleted_at' => null]);
        $this->assertDatabaseHas('lodging_rooms', ['id' => $room->id, 'name' => 'Original room']);
        $this->assertDatabaseHas('lodgings', ['slug' => 'hosted-demo-jinja-bnb', 'type' => 'bnb']);
        $this->getJson('/api/v1/lodgings')->assertOk()->assertJsonCount(3, 'data');
    }

    public function test_reruns_preserve_real_data_admin_edits_and_deleted_samples(): void
    {
        $real = Lodging::factory()->create(['title' => 'Existing lodging']);
        $original = $real->fresh()->getAttributes();
        $this->seed(HostedDemoLodgingSeeder::class);
        $ids = Lodging::pluck('public_id')->all();
        $host = User::where('email', 'hosted.lodging.demo@example.com')->firstOrFail();
        $hostAttributes = $host->getAttributes();
        $hidden = Lodging::where('slug', 'hosted-demo-kampala-hotel')->firstOrFail();
        $hidden->update(['is_available' => false, 'title' => 'DEMO: Edited hotel']);
        $room = $hidden->rooms()->sole();
        $room->update(['name' => 'Edited room', 'is_available' => false, 'price' => 250000]);
        $roomAttributes = $room->fresh()->getAttributes();
        Lodging::where('slug', 'hosted-demo-entebbe-guesthouse')->firstOrFail()->rooms()->delete();
        $deleted = Lodging::where('slug', 'hosted-demo-jinja-bnb')->firstOrFail();
        $deleted->delete();

        $this->seed(HostedDemoLodgingSeeder::class);
        $this->assertEqualsCanonicalizing($ids, Lodging::withTrashed()->pluck('public_id')->all());
        $this->assertSame($original, $real->fresh()->getAttributes());
        $this->assertSame($hostAttributes, $host->fresh()->getAttributes());
        $this->assertSame($roomAttributes, $room->fresh()->getAttributes());
        $this->assertSame('DEMO: Edited hotel', $hidden->fresh()->title);
        $this->assertFalse($hidden->fresh()->is_available);
        $this->assertTrue($deleted->fresh()->trashed());
        $this->assertDatabaseCount('lodging_rooms', 2);
        Http::assertSentCount(3);
    }

    public function test_missing_photos_can_be_retried_without_duplicate_lodgings_or_rooms(): void
    {
        $this->failPhotos = true;
        $this->seed(HostedDemoLodgingSeeder::class);
        $this->assertDatabaseCount('lodgings', 3);
        $this->assertDatabaseCount('lodging_rooms', 3);
        $this->assertDatabaseCount('media', 0);
        $this->failPhotos = false;
        $this->seed(HostedDemoLodgingSeeder::class);
        $this->seed(HostedDemoLodgingSeeder::class);
        $this->assertDatabaseCount('lodgings', 3);
        $this->assertDatabaseCount('lodging_rooms', 3);
        $this->assertDatabaseCount('media', 6);
        Http::assertSentCount(6);
    }

    public function test_a_conflicting_host_is_not_modified(): void
    {
        $host = User::factory()->create(['email' => 'hosted.lodging.demo@example.com', 'metadata' => []]);
        $original = $host->fresh()->getAttributes();
        try {
            $this->seed(HostedDemoLodgingSeeder::class);
            $this->fail('A conflicting account must stop seeding.');
        } catch (\RuntimeException $error) {
            $this->assertStringContainsString('already used', $error->getMessage());
        }
        $this->assertSame($original, $host->fresh()->getAttributes());
        $this->assertDatabaseCount('lodgings', 0);
        Http::assertNothingSent();
    }

    public function test_a_conflicting_slug_rolls_back_all_new_lodgings_and_rooms(): void
    {
        $real = Lodging::factory()->create(['slug' => 'hosted-demo-entebbe-guesthouse']);
        $original = $real->fresh()->getAttributes();
        try {
            $this->seed(HostedDemoLodgingSeeder::class);
            $this->fail('A conflicting slug must stop seeding.');
        } catch (QueryException $error) {
            $this->assertDatabaseCount('lodgings', 1);
            $this->assertDatabaseCount('lodging_rooms', 0);
            $this->assertDatabaseCount('users', 1);
        }
        $this->assertSame($original, $real->fresh()->getAttributes());
        Http::assertNothingSent();
    }

    public function test_property_and_lodging_seeders_can_run_together_repeatedly(): void
    {
        $this->seed([HostedDemoPropertySeeder::class, HostedDemoLodgingSeeder::class]);
        $this->seed([HostedDemoPropertySeeder::class, HostedDemoLodgingSeeder::class]);
        $this->assertDatabaseCount('properties', 3);
        $this->assertDatabaseCount('lodgings', 3);
        $this->assertDatabaseCount('lodging_rooms', 3);
        $this->assertDatabaseCount('users', 2);
        $this->assertDatabaseCount('media', 9);
    }
}
