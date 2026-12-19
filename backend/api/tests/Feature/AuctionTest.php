<?php

namespace Tests\Feature;

use App\Events\AuctionUpdated;
use App\Events\BidPlaced;
use App\Models\Auction;
use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Str;
use Tests\Concerns\VerifiesPropertyOwners;
use Tests\TestCase;

class AuctionTest extends TestCase
{
    use RefreshDatabase;
    use VerifiesPropertyOwners;

    public function test_pausing_a_property_hides_its_auction_and_prevents_new_bids_and_auctions(): void
    {
        $seller = User::factory()->create();
        $property = Property::factory()->create(['owner_id' => $seller->id, 'is_available' => false]);
        $auction = Auction::create([
            'public_id' => Str::uuid(),
            'property_id' => $property->id, 'seller_id' => $seller->id,
            'start_time' => now()->subHour(), 'end_time' => now()->addHour(),
            'starting_price' => 100000, 'status' => 'active',
        ]);
        $this->getJson('/api/v1/auctions')->assertOk()->assertJsonCount(0, 'data');
        $this->getJson("/api/v1/auctions/{$auction->public_id}")->assertNotFound();
        $this->actingAs(User::factory()->create())->postJson("/api/v1/auctions/{$auction->public_id}/bid", [
            'amount' => 110000,
        ])->assertNotFound();
        $this->actingAs($seller)->postJson('/api/v1/auctions', [
            'property_id' => $property->public_id, 'start_time' => now()->addDay(),
            'end_time' => now()->addDays(2), 'starting_price' => 100000,
        ])->assertConflict();
        $this->assertDatabaseCount('bids', 0);
        $this->assertDatabaseCount('auctions', 1);
        $auction->update(['status' => 'scheduled']);
        $this->artisan('auction:close')->assertSuccessful();
        $this->assertSame('scheduled', $auction->fresh()->status);
    }

    public function test_employee_without_current_authorization_cannot_auction_company_property(): void
    {
        $employee = User::factory()->create();
        $organization = PropertyOrganization::create([
            'legal_name' => 'Test Property Ltd', 'representative_id' => User::factory()->create()->id,
        ]);
        $property = Property::factory()->create(['owner_id' => $employee->id, 'property_organization_id' => $organization->id]);
        $this->actingAs($employee)->postJson('/api/v1/auctions', [
            'property_id' => $property->public_id, 'start_time' => now()->addDay(),
            'end_time' => now()->addDays(2), 'starting_price' => 100000,
        ])->assertForbidden();
        $this->assertDatabaseCount('auctions', 0);
    }

    public function test_user_can_create_auction()
    {
        $user = User::factory()->create();
        $this->verifyPropertyOwner($user);
        $property = Property::factory()->create(['owner_id' => $user->id, 'status' => 'approved']);

        $response = $this->actingAs($user)->postJson('/api/v1/auctions', [
            'property_id' => $property->public_id,
            'start_time' => now()->addDay(),
            'end_time' => now()->addDays(2),
            'starting_price' => 100000,
            'reserve_price' => 150000,
        ]);

        $response->assertStatus(201);
        $this->assertDatabaseHas('auctions', [
            'property_id' => $property->id,
            'starting_price' => 100000,
        ]);
    }

    public function test_user_can_place_bid()
    {
        $this->withoutExceptionHandling();
        Event::fake();

        $seller = User::factory()->create();
        $buyer = User::factory()->create();
        $property = Property::factory()->create(['owner_id' => $seller->id, 'status' => 'approved']);

        $auction = Auction::create([
            'public_id' => Str::uuid(),
            'property_id' => $property->id,
            'seller_id' => $seller->id,
            'start_time' => now()->subHour(),
            'end_time' => now()->addHour(),
            'starting_price' => 100000,
            'status' => 'active',
        ]);

        $response = $this->actingAs($buyer)->postJson("/api/v1/auctions/{$auction->public_id}/bid", [
            'amount' => 110000,
        ]);

        $response->assertStatus(201);
        $this->assertDatabaseHas('bids', [
            'auction_id' => $auction->id,
            'user_id' => $buyer->id,
            'amount' => 110000,
        ]);

        Event::assertDispatched(BidPlaced::class);
    }

    public function test_auction_closes_correctly()
    {
        Event::fake();

        $seller = User::factory()->create();
        $buyer = User::factory()->create();
        $property = Property::factory()->create(['owner_id' => $seller->id, 'status' => 'approved']);

        $auction = Auction::create([
            'public_id' => Str::uuid(),
            'property_id' => $property->id,
            'seller_id' => $seller->id,
            'start_time' => now()->subDays(2),
            'end_time' => now()->subDay(), // Ended yesterday
            'starting_price' => 100000,
            'status' => 'active',
        ]);

        // Place a winning bid
        $auction->bids()->create([
            'public_id' => Str::uuid(),
            'user_id' => $buyer->id,
            'amount' => 120000,
        ]);

        $this->artisan('auction:close')
            ->assertExitCode(0);

        $auction->refresh();

        $this->assertEquals('completed', $auction->status);
        $this->assertNotNull($auction->winning_bid_id);

        Event::assertDispatched(AuctionUpdated::class);
    }

    public function test_auction_payloads_keep_bidders_and_reserve_private(): void
    {
        $seller = User::factory()->create();
        $bidder = User::factory()->create();
        $property = Property::factory()->create(['owner_id' => $seller->id, 'status' => 'approved']);
        $auction = Auction::create([
            'property_id' => $property->id, 'seller_id' => $seller->id,
            'start_time' => now()->subMinute(), 'end_time' => now()->addHour(),
            'starting_price' => 100, 'reserve_price' => 150, 'status' => 'scheduled',
        ]);
        $this->artisan('auction:close')->assertSuccessful();
        $this->assertSame('active', $auction->fresh()->status);

        $bid = $auction->bids()->create([
            'user_id' => $bidder->id, 'amount' => 120, 'ip_address' => '192.0.2.10',
            'user_agent' => 'private agent',
        ]);
        $this->getJson("/api/v1/auctions/{$auction->public_id}")->assertOk()
            ->assertJsonPath('bids.0.public_id', $bid->public_id)
            ->assertJsonMissingPath('reserve_price')
            ->assertJsonMissingPath('bids.0.user')
            ->assertJsonMissingPath('bids.0.user_id')
            ->assertJsonMissingPath('bids.0.ip_address')
            ->assertJsonMissingPath('highest_bid.user_agent');

        $this->assertArrayNotHasKey('ip_address', (new BidPlaced($bid))->broadcastWith()['bid']);
        $this->assertArrayNotHasKey('reserve_price', (new AuctionUpdated($auction))->broadcastWith()['auction']);
    }

    public function test_bids_need_a_live_auction_and_a_property_has_one_auction_at_a_time(): void
    {
        $seller = User::factory()->create();
        $this->verifyPropertyOwner($seller);
        $property = Property::factory()->create(['owner_id' => $seller->id, 'status' => 'approved', 'is_available' => true]);
        $auction = Auction::create([
            'public_id' => Str::uuid(),
            'property_id' => $property->id, 'seller_id' => $seller->id,
            'start_time' => now()->addDay(), 'end_time' => now()->addDays(2),
            'starting_price' => 100000, 'status' => 'scheduled',
        ]);

        $this->actingAs(User::factory()->create())->postJson("/api/v1/auctions/{$auction->public_id}/bid", ['amount' => 110000])
            ->assertStatus(400)->assertExactJson(['message' => 'Auction is not active']);
        $this->actingAs($seller)->postJson("/api/v1/auctions/{$auction->public_id}/bid", ['amount' => 'not a number'])
            ->assertStatus(422)->assertExactJson(['message' => 'Sellers cannot bid on their own auctions.']);
        $this->actingAs($seller)->postJson('/api/v1/auctions', [
            'property_id' => $property->public_id, 'start_time' => now()->addDays(3),
            'end_time' => now()->addDays(4), 'starting_price' => 100000,
        ])->assertConflict()->assertJsonPath('message', 'This property already has an upcoming or live auction.');
        $this->assertDatabaseCount('bids', 0);
        $this->assertDatabaseCount('auctions', 1);
    }
}
