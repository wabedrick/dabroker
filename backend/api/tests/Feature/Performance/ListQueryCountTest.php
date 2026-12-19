<?php

namespace Tests\Feature\Performance;

use App\Models\Booking;
use App\Models\Lodging;
use App\Models\Property;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Database\Events\QueryExecuted;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\DB;
use Tests\TestCase;

/**
 * Lists must not run one extra query per row (N+1): each endpoint runs the
 * same number of queries for 2 rows as for 6.
 */
class ListQueryCountTest extends TestCase
{
    use RefreshDatabase;

    private User $me;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(BasePermissionsSeeder::class);
        $this->me = User::factory()->create();
        $this->me->assignRole('super_admin');
    }

    private function addRows(int $total): void
    {
        for ($i = Property::query()->where('owner_id', $this->me->id)->count(); $i < $total; $i++) {
            // One city, so a property's details always have similar listings.
            Property::factory()->create(['owner_id' => $this->me->id, 'is_available' => true, 'city' => 'Kampala']);
            $other = Property::factory()->create(['is_available' => true, 'city' => 'Kampala']);
            $myLodging = Lodging::factory()->create(['host_id' => $this->me->id, 'status' => 'approved', 'is_available' => true]);
            $otherLodging = Lodging::factory()->create(['status' => 'approved', 'is_available' => true]);
            $this->me->favoriteProperties()->attach($other->id);
            $otherLodging->favoritedBy()->attach($this->me->id);
            Booking::factory()->create(['lodging_id' => $myLodging->id]);
        }
    }

    private function queriesFor(string $path, bool $signedIn): int
    {
        // Warm once so one-off work (such as caching permissions) is not counted.
        $this->app['auth']->forgetGuards();
        ($signedIn ? $this->actingAs($this->me, 'sanctum') : $this)->getJson("/api/v1/$path")->assertOk();
        $count = 0;
        DB::listen(function () use (&$count): void {
            $count++;
        });
        $this->app['auth']->forgetGuards();
        $request = $signedIn ? $this->actingAs($this->me, 'sanctum') : $this;
        $request->getJson("/api/v1/$path")->assertOk();
        $this->app['events']->forget(QueryExecuted::class);

        return $count;
    }

    public function test_list_endpoints_do_not_query_once_per_row(): void
    {
        $endpoints = [
            ['properties', false], ['properties', true], ['lodgings', false], ['lodgings', true],
            ['owner/properties', true], ['host/lodgings', true], ['favorites/properties', true],
            ['favorites/lodgings', true], ['admin/properties', true], ['admin/lodgings', true], ['admin/users', true],
        ];

        $this->addRows(2);
        $few = [];
        foreach ($endpoints as [$path, $signedIn]) {
            $few[] = $this->queriesFor($path, $signedIn);
        }

        $this->addRows(6);
        foreach ($endpoints as $i => [$path, $signedIn]) {
            $this->assertSame($few[$i], $this->queriesFor($path, $signedIn), "$path runs a query per row");
        }
    }

    public function test_property_details_load_similar_listings_together(): void
    {
        $this->addRows(2);
        $property = Property::query()->where('owner_id', $this->me->id)->firstOrFail();
        $few = $this->queriesFor("properties/{$property->public_id}", false);

        $this->addRows(6);
        $this->assertSame($few, $this->queriesFor("properties/{$property->public_id}", false));
    }

    public function test_booking_lists_render_without_lazy_loading(): void
    {
        $this->addRows(2);
        Booking::factory()->create(['user_id' => $this->me->id, 'lodging_id' => Lodging::query()->value('id')]);

        foreach (['bookings', 'host/bookings', 'buyer/dashboard'] as $path) {
            $this->queriesFor($path, true);
        }
        $this->assertTrue(true, 'strict mode throws on any lazy load or missing column');
    }
}
