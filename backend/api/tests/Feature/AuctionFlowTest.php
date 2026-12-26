<?php

namespace Tests\Feature;

use App\Models\Auction;
use App\Models\MarketplaceVerification;
use App\Models\Property;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\Storage;
use Tests\Concerns\VerifiesPropertyOwners;
use Tests\TestCase;

class AuctionFlowTest extends TestCase
{
    use RefreshDatabase, VerifiesPropertyOwners;

    protected function setUp(): void
    {
        parent::setUp();
        Event::fake([\App\Events\BidPlaced::class, \App\Events\AuctionUpdated::class]);
    }

    private function auction(array $attributes = []): Auction
    {
        $property = Property::factory()->create(['status' => 'approved', 'is_available' => true, 'currency' => 'UGX']);

        return Auction::create(array_merge([
            'property_id' => $property->id, 'seller_id' => $property->owner_id,
            'start_time' => now()->subHour(), 'end_time' => now()->addHour(),
            'starting_price' => 100000, 'status' => 'active',
        ], $attributes));
    }

    public function test_private_bid_status_identifies_only_the_current_viewers_participation(): void
    {
        $auction = $this->auction();
        $first = User::factory()->create();
        $leader = User::factory()->create();
        $auction->bids()->create(['user_id' => $first->id, 'amount' => 101000]);
        $auction->bids()->create(['user_id' => $leader->id, 'amount' => 102000]);
        $path = '/api/v1/auctions/'.$auction->public_id;
        $this->getJson($path)->assertOk()->assertJsonMissingPath('viewer_bid_status');
        $this->actingAs($first, 'sanctum')->getJson($path)->assertOk()->assertJsonPath('viewer_bid_status', 'outbid')
            ->assertJsonMissingPath('highest_bid.user_id')->assertJsonMissingPath('bids.0.user');
        $this->getJson('/api/v1/auctions')->assertOk()->assertJsonPath('data.0.viewer_bid_status', 'outbid');
        $this->actingAs($leader, 'sanctum')->getJson($path)->assertOk()->assertJsonPath('viewer_bid_status', 'leading');
        $this->actingAs(User::factory()->create(), 'sanctum')->getJson($path)->assertOk()->assertJsonPath('viewer_bid_status', 'none');
        $this->actingAs($auction->seller, 'sanctum')->getJson($path)->assertOk()->assertJsonPath('viewer_bid_status', 'owner');
    }

    public function test_completed_auction_reports_the_winner_without_publishing_their_identity(): void
    {
        $auction = $this->auction();
        $first = User::factory()->create();
        $winner = User::factory()->create();
        $auction->bids()->create(['user_id' => $first->id, 'amount' => 101000]);
        $auction->bids()->create(['user_id' => $winner->id, 'amount' => 102000]);
        $auction->update(['end_time' => now()->subSecond()]);
        $path = '/api/v1/auctions/'.$auction->public_id;
        $this->actingAs($winner, 'sanctum')->getJson($path)->assertOk()->assertJsonPath('status', 'completed')
            ->assertJsonPath('viewer_bid_status', 'won')->assertJsonMissingPath('highest_bid.user_id')->assertJsonMissingPath('reserve_price');
        $this->actingAs($first, 'sanctum')->getJson($path)->assertOk()->assertJsonPath('viewer_bid_status', 'not_selected');
        $this->app['auth']->forgetGuards();
        $this->getJson($path)->assertOk()->assertJsonMissingPath('viewer_bid_status');
    }

    public function test_unsold_and_cancelled_participation_does_not_reveal_the_reserve(): void
    {
        $auction = $this->auction(['reserve_price' => 200000]);
        $bidder = User::factory()->create();
        $auction->bids()->create(['user_id' => $bidder->id, 'amount' => 101000]);
        $auction->update(['end_time' => now()->subSecond()]);
        $path = '/api/v1/auctions/'.$auction->public_id;
        $this->actingAs($bidder, 'sanctum')->getJson($path)->assertOk()->assertJsonPath('viewer_bid_status', 'unsold')
            ->assertJsonMissingPath('reserve_price')->assertJsonMissingPath('bids.0.ip_address');
        $auction->update(['status' => 'cancelled']);
        $this->getJson($path)->assertOk()->assertJsonPath('viewer_bid_status', 'cancelled');
    }

    public function test_all_status_filters_include_scheduled_and_finished_auctions(): void
    {
        $live = $this->auction();
        $upcoming = $this->auction(['status' => 'scheduled', 'start_time' => now()->addHour(), 'end_time' => now()->addDay()]);
        $ended = $this->auction(['end_time' => now()->subMinute()]);
        $this->getJson('/api/v1/auctions')->assertOk()->assertJsonCount(3, 'data');
        foreach (['live' => $live, 'upcoming' => $upcoming, 'ended' => $ended] as $status => $auction) {
            $this->getJson('/api/v1/auctions?status='.$status)->assertOk()->assertJsonCount(1, 'data')
                ->assertJsonPath('data.0.public_id', $auction->public_id)->assertHeader('Cache-Control', 'no-store, private');
        }
        $this->assertSame('unsold', $ended->fresh()->status);
    }

    public function test_filtering_and_property_scope_happen_before_pagination(): void
    {
        $upcoming = $this->auction(['status' => 'scheduled', 'start_time' => now()->addHour()]);
        $live = $this->auction();
        $this->auction();
        $this->getJson('/api/v1/auctions?status=upcoming&per_page=1')->assertOk()
            ->assertJsonPath('data.0.public_id', $upcoming->public_id)->assertJsonPath('last_page', 1);
        $this->getJson('/api/v1/auctions?status=live&per_page=1&page=2')->assertOk()->assertJsonCount(1, 'data')->assertJsonPath('last_page', 2);
        $this->getJson('/api/v1/auctions?property='.$live->property->public_id)->assertOk()
            ->assertJsonCount(1, 'data')->assertJsonPath('data.0.public_id', $live->public_id);
        $this->getJson('/api/v1/auctions?status=invalid')->assertUnprocessable();
        $this->getJson('/api/v1/auctions?per_page=100000')->assertUnprocessable();
    }

    public function test_due_auction_accepts_bids_without_waiting_for_cron_and_reports_server_minimum(): void
    {
        $auction = $this->auction(['status' => 'scheduled']);
        $this->actingAs($this->verifiedBidder(), 'sanctum')->postJson('/api/v1/auctions/'.$auction->public_id.'/bid', ['amount' => '101000.00'])->assertCreated();
        $this->assertSame('active', $auction->fresh()->status);
        $this->getJson('/api/v1/auctions/'.$auction->public_id)->assertOk()->assertJsonPath('bid_count', 1)
            ->assertJsonPath('minimum_next_bid', '102000.00')->assertJsonPath('bid_increment', '1000.00')
            ->assertJsonMissingPath('reserve_price')->assertJsonMissingPath('bids.0.user_id')->assertJsonMissingPath('bids.0.ip_address');
    }

    public function test_bids_reject_guests_sellers_early_and_late_requests(): void
    {
        $auction = $this->auction();
        $path = '/api/v1/auctions/'.$auction->public_id.'/bid';
        $this->postJson($path, ['amount' => 101000])->assertUnauthorized();
        $this->actingAs(User::findOrFail($auction->seller_id), 'sanctum')->postJson($path, ['amount' => 101000])->assertUnprocessable();
        $this->actingAs(User::factory()->create(), 'sanctum');
        $auction->update(['status' => 'scheduled', 'start_time' => now()->addMinutes(10)]);
        $this->postJson($path, ['amount' => 101000])->assertStatus(400);
        $auction->update(['status' => 'active', 'start_time' => now()->subHour(), 'end_time' => now()->subSecond()]);
        $this->postJson($path, ['amount' => 101000])->assertStatus(400);
        $this->assertDatabaseCount('bids', 0);
    }

    public function test_only_people_with_a_current_approved_identity_can_bid(): void
    {
        $auction = $this->auction();
        $path = '/api/v1/auctions/'.$auction->public_id;
        $this->getJson($path)->assertOk()->assertJsonMissingPath('viewer_identity_verified');
        $bidder = User::factory()->create();
        $this->actingAs($bidder, 'sanctum');
        $refused = function () use ($path): void {
            $this->getJson($path)->assertOk()->assertJsonPath('viewer_identity_verified', false);
            $this->postJson($path.'/bid', ['amount' => 101000])->assertForbidden()
                ->assertJsonPath('code', 'identity_verification_required');
            $this->assertDatabaseCount('bids', 0);
        };

        $refused();
        $this->verifyPropertyOwner($bidder);
        $case = MarketplaceVerification::where('submitted_by', $bidder->id)->sole();
        foreach (['pending', 'under_review', 'rejected', 'suspended'] as $status) {
            $case->update(['status' => $status]);
            $refused();
        }
        $case->update(['status' => 'approved']);
        $name = $bidder->name;
        $bidder->update(['name' => 'Somebody Else']);
        $refused();
        $bidder->update(['name' => $name]);

        $this->getJson($path)->assertOk()->assertJsonPath('viewer_identity_verified', true);
        $this->postJson($path.'/bid', ['amount' => 101000])->assertCreated();
        $this->getJson('/api/v1/auctions')->assertOk()->assertJsonMissingPath('data.0.viewer_identity_verified');
    }

    public function test_an_ordinary_buyer_can_verify_and_then_bid(): void
    {
        Storage::fake('private');
        $this->seed(BasePermissionsSeeder::class);
        $auction = $this->auction();
        $path = '/api/v1/auctions/'.$auction->public_id.'/bid';
        $buyer = User::factory()->create(['preferred_role' => 'buyer'])->assignRole('buyer');
        $id = $this->actingAs($buyer, 'sanctum')->postJson('/api/v1/marketplace/verifications', [
            'kind' => 'identity', 'consent' => true, 'consent_version' => config('marketplace.consent_version', 'v1'),
            'documents' => [UploadedFile::fake()->createWithContent('id.pdf', "%PDF-1.4\ntest")],
        ])->assertCreated()->json('data.id');
        $this->postJson($path, ['amount' => 101000])->assertForbidden();

        $this->actingAs(User::factory()->create()->assignRole('admin'), 'sanctum')
            ->patchJson("/api/v1/admin/marketplace/verifications/{$id}", ['status' => 'approved', 'reason' => 'Documents match'])->assertOk();
        $this->actingAs($buyer, 'sanctum')->postJson($path, ['amount' => 101000])->assertCreated();
    }

    public function test_minimum_increment_and_precision_are_enforced_against_latest_price(): void
    {
        $auction = $this->auction();
        $this->actingAs($this->verifiedBidder(), 'sanctum');
        $path = '/api/v1/auctions/'.$auction->public_id.'/bid';
        $this->postJson($path, ['amount' => '100000.01'])->assertUnprocessable()->assertJsonPath('minimum_next_bid', '101000.00');
        $this->postJson($path, ['amount' => '101000.001'])->assertUnprocessable();
        $this->postJson($path, ['amount' => '101000.00'])->assertCreated();
        $this->postJson($path, ['amount' => '101000.00'])->assertUnprocessable()->assertJsonPath('minimum_next_bid', '102000.00');
        $this->assertDatabaseCount('bids', 1);
        // The auction keeps the currency its bids were placed in.
        $auction->property->update(['currency' => 'USD']);
        $this->getJson('/api/v1/auctions/'.$auction->public_id)->assertJsonPath('currency', 'UGX')
            ->assertJsonPath('bid_increment', '1000.00')->assertJsonPath('minimum_next_bid', '102000.00');
        $this->postJson($path, ['amount' => '102000.50'])->assertCreated();
    }

    public function test_owner_can_schedule_once_and_reserve_stays_private(): void
    {
        $owner = User::factory()->create();
        $this->verifyPropertyOwner($owner);
        $property = Property::factory()->create(['owner_id' => $owner->id, 'status' => 'approved', 'is_available' => true]);
        $data = ['property_id' => $property->public_id, 'start_time' => now()->addHour(), 'end_time' => now()->addDay(),
            'starting_price' => 100000, 'reserve_price' => 150000];
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/auctions', $data)->assertCreated()
            ->assertJsonPath('status', 'scheduled')->assertJsonMissingPath('reserve_price');
        $this->postJson('/api/v1/auctions', $data)->assertConflict();
        $this->assertDatabaseCount('auctions', 1);
        $data['reserve_price'] = 50000;
        $this->postJson('/api/v1/auctions', $data)->assertUnprocessable();
        $this->actingAs(User::factory()->create(), 'sanctum');
        $data['reserve_price'] = 150000;
        $this->postJson('/api/v1/auctions', $data)->assertForbidden();
    }

    public function test_close_is_idempotent_and_honors_private_reserve(): void
    {
        $auction = $this->auction(['reserve_price' => 150000]);
        $bid = $auction->bids()->create(['user_id' => User::factory()->create()->id, 'amount' => 120000]);
        $auction->update(['end_time' => now()->subSecond()]);
        $path = '/api/v1/auctions/'.$auction->public_id;
        $this->getJson($path)->assertOk()->assertJsonPath('status', 'unsold');
        $this->assertNull($auction->fresh()->winning_bid_id);
        $this->getJson($path)->assertOk();
        Event::assertDispatchedTimes(\App\Events\AuctionUpdated::class, 1);
        $winner = $this->auction();
        $win = $winner->bids()->create(['user_id' => $bid->user_id, 'amount' => 120000]);
        $winner->update(['end_time' => now()->subSecond()]);
        $this->getJson('/api/v1/auctions/'.$winner->public_id)->assertOk()->assertJsonPath('status', 'completed');
        $this->assertSame($win->id, $winner->fresh()->winning_bid_id);
    }

    public function test_broadcast_outage_does_not_turn_an_accepted_bid_into_an_error(): void
    {
        // Force the broadcaster's queue call to fail after the bid commits.
        $dispatcher = new \Illuminate\Events\Dispatcher(app());
        $dispatcher->setTransactionManagerResolver(fn () => app('db.transactions'));
        Event::swap($dispatcher);
        $broadcaster = \Mockery::mock(\Illuminate\Broadcasting\BroadcastManager::class);
        $broadcaster->shouldReceive('queue')->once()->andThrow(new \RuntimeException('Test broadcaster unavailable'));
        app()->instance(\Illuminate\Contracts\Broadcasting\Factory::class, $broadcaster);
        $auction = $this->auction();
        $this->actingAs($this->verifiedBidder(), 'sanctum')->postJson('/api/v1/auctions/'.$auction->public_id.'/bid', ['amount' => 101000])->assertCreated();
        $this->assertDatabaseHas('bids', ['auction_id' => $auction->id, 'amount' => 101000]);
        $this->assertSame('101000.00', $auction->fresh()->current_price);
    }

    public function test_auction_property_saved_flag_is_private_to_the_account(): void
    {
        $auction = $this->auction();
        $first = User::factory()->create();
        $this->actingAs($first, 'sanctum')->postJson('/api/v1/favorites/properties/'.$auction->property->public_id)->assertCreated();
        $this->getJson('/api/v1/auctions')->assertOk()->assertJsonPath('data.0.property.is_favorited', true);
        $this->actingAs(User::factory()->create(), 'sanctum')->getJson('/api/v1/auctions')->assertOk()->assertJsonPath('data.0.property.is_favorited', false);
    }
}
