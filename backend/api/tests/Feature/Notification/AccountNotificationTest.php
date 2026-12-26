<?php

namespace Tests\Feature\Notification;

use App\Enums\PropertyStatus;
use App\Models\Auction;
use App\Models\Booking;
use App\Models\Lodging;
use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Models\User;
use App\Notifications\AccountNotification;
use App\Notifications\NewBookingNotification;
use App\Services\AuctionLifecycle;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\Storage;
use Tests\Concerns\VerifiesPropertyOwners;
use Tests\TestCase;

class AccountNotificationTest extends TestCase
{
    use RefreshDatabase, VerifiesPropertyOwners;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(BasePermissionsSeeder::class);
        Event::fake([\App\Events\BidPlaced::class, \App\Events\AuctionUpdated::class]);
    }

    /** @return list<string> */
    private function types(User $user): array
    {
        return $user->fresh()->notifications()->get()->map(fn ($n) => $n->data['type'] ?? $n->type)->all();
    }

    private function staff(string $role = 'admin'): User
    {
        $user = User::factory()->create(['status' => 'active']);
        $user->assignRole($role);
        $user->givePermissionTo(['admin.verify_users', 'properties.approve']);

        return $user;
    }

    public function test_inbox_lists_every_entry_in_one_shape_and_tracks_reading(): void
    {
        $user = User::factory()->create();
        $other = User::factory()->create();
        $booking = Booking::factory()->create(['lodging_id' => Lodging::factory()->create(['host_id' => $user->id])->id]);
        $user->notify(new NewBookingNotification($booking->load('lodging', 'user')));
        $user->notify(new AccountNotification('auction.outbid', 'You have been outbid', 'Bid again.',
            AccountNotification::target('auction', 'auction-1')));
        $other->notify(new AccountNotification('general', 'Private', 'Not yours.'));

        $this->actingAs($user, 'sanctum');
        $this->getJson('/api/v1/notifications/counters')->assertJsonPath('data.unread_notifications', 2);
        $entries = $this->getJson('/api/v1/notifications')->assertOk()
            ->assertJsonCount(2, 'data')->assertJsonPath('meta.total', 2)->json('data');
        $byType = collect($entries)->keyBy('type');
        $this->assertSame('You have been outbid', $byType['auction.outbid']['title']);
        $this->assertSame(['kind' => 'auction', 'id' => 'auction-1'], $byType['auction.outbid']['target']);
        // Stored before titles and targets existed: mapped to the same shape.
        $this->assertSame('New booking request', $byType['booking.requested']['title']);
        $this->assertSame(['kind' => 'booking', 'id' => $booking->public_id], $byType['booking.requested']['target']);
        $this->assertNull($byType['booking.requested']['read_at']);

        $this->postJson('/api/v1/notifications/'.$byType['auction.outbid']['id'].'/read')
            ->assertOk()->assertJsonPath('data.id', $byType['auction.outbid']['id']);
        $this->getJson('/api/v1/notifications/counters')->assertJsonPath('data.unread_notifications', 1);
        $foreign = $other->notifications()->firstOrFail()->id;
        $this->postJson("/api/v1/notifications/{$foreign}/read")->assertNotFound();
        $this->postJson('/api/v1/notifications/read-all')->assertOk();
        $this->getJson('/api/v1/notifications/counters')->assertJsonPath('data.unread_notifications', 0);
        $this->assertNull($other->notifications()->firstOrFail()->read_at);
    }

    public function test_simultaneous_activity_entries_have_stable_pages_and_read_all_covers_both(): void
    {
        $this->freezeTime();
        $user = User::factory()->create();
        foreach (range(1, 21) as $number) {
            $user->notify(new AccountNotification('general', "Update $number", ''));
        }
        $this->actingAs($user, 'sanctum');
        $first = $this->getJson('/api/v1/notifications')->assertOk()->assertJsonCount(20, 'data')
            ->assertJsonPath('meta.last_page', 2)->json('data');
        $last = $this->getJson('/api/v1/notifications?page=2')->assertOk()->assertJsonCount(1, 'data')->json('data');
        $ids = array_column([...$first, ...$last], 'id');
        $this->assertCount(21, array_unique($ids));
        $this->assertSame($user->notifications()->reorder('id', 'desc')->pluck('id')->all(), $ids);
        $this->postJson('/api/v1/notifications/read-all')->assertOk();
        $this->assertNotNull($this->getJson('/api/v1/notifications?page=2')->assertOk()->json('data.0.read_at'));
    }

    public function test_booking_changes_reach_the_other_party_only(): void
    {
        $host = User::factory()->create();
        $guest = User::factory()->create();
        $lodging = Lodging::factory()->create(['host_id' => $host->id, 'total_rooms' => 5, 'is_available' => true]);
        $book = fn () => Booking::factory()->create([
            'user_id' => $guest->id, 'lodging_id' => $lodging->id, 'status' => 'pending', 'rooms_count' => 1,
            'check_in' => now()->addDays(3), 'check_out' => now()->addDays(5),
        ]);

        $this->actingAs($host, 'sanctum')->postJson('/api/v1/host/bookings/'.$book()->public_id.'/approve')->assertOk();
        $this->postJson('/api/v1/host/bookings/'.$book()->public_id.'/reject', ['reason' => 'Repairs'])->assertOk();
        $this->assertTrue($guest->notifications()->get()->contains(
            fn ($item) => str_contains($item->data['body'], 'Repairs')
        ));
        $this->assertSame(['booking.confirmed', 'booking.declined'], collect($this->types($guest))->sort()->values()->all());

        $this->actingAs($guest, 'sanctum')->patchJson('/api/v1/bookings/'.$book()->public_id, ['status' => 'cancelled'])->assertOk();
        $this->assertSame(['booking.cancelled_by_guest'], $this->types($host));
        $this->assertCount(2, $this->types($guest), 'guests are not told about their own cancellation');
    }

    public function test_listing_decisions_reach_the_owner(): void
    {
        $admin = $this->staff();
        $approved = Property::factory()->create(['status' => PropertyStatus::Pending]);
        $rejected = Property::factory()->create(['status' => PropertyStatus::Pending]);
        $this->verifyPropertyOwner($approved->owner);

        $this->actingAs($admin, 'sanctum')->postJson("/api/v1/admin/properties/{$approved->public_id}/approve")->assertOk();
        $this->postJson("/api/v1/admin/properties/{$rejected->public_id}/reject", ['reason' => 'Photos do not match the address'])->assertOk();

        $this->assertSame(['listing.approved'], $this->types($approved->owner));
        $entry = $rejected->owner->fresh()->notifications()->firstOrFail()->data;
        $this->assertSame('listing.rejected', $entry['type']);
        $this->assertStringContainsString('Photos do not match the address', $entry['body']);
        $this->assertSame(['kind' => 'property', 'id' => $rejected->public_id], $entry['target']);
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

    public function test_bids_notify_the_seller_and_the_outbid_leader(): void
    {
        $auction = $this->auction();
        [$first, $second] = [$this->verifiedBidder(), $this->verifiedBidder()];
        $path = '/api/v1/auctions/'.$auction->public_id.'/bid';

        $this->actingAs($first, 'sanctum')->postJson($path, ['amount' => '101000.00'])->assertCreated();
        $this->actingAs($first, 'sanctum')->postJson($path, ['amount' => '102000.00'])->assertCreated();
        $this->assertSame([], $this->types($first), 'raising your own lead is not an outbid');
        $this->actingAs($second, 'sanctum')->postJson($path, ['amount' => '103000.00'])->assertCreated();

        $this->assertSame(['auction.outbid'], $this->types($first));
        $this->assertSame([], $this->types($second));
        $this->assertSame(['auction.bid_received', 'auction.bid_received', 'auction.bid_received'], $this->types(User::find($auction->seller_id)));
    }

    public function test_closing_an_auction_notifies_seller_and_winner(): void
    {
        $sold = $this->auction();
        $winner = $this->verifiedBidder();
        $this->actingAs($winner, 'sanctum')->postJson('/api/v1/auctions/'.$sold->public_id.'/bid', ['amount' => '101000.00'])->assertCreated();
        $unsold = $this->auction();
        $sold->update(['end_time' => now()->subMinute()]);
        $unsold->update(['end_time' => now()->subMinute()]);

        app(AuctionLifecycle::class)->refreshDue();
        app(AuctionLifecycle::class)->refreshDue();

        $this->assertSame(['auction.won'], $this->types($winner));
        $this->assertContains('auction.sold', $this->types(User::find($sold->seller_id)));
        $this->assertSame(['auction.ended_unsold'], $this->types(User::find($unsold->seller_id)));
    }

    public function test_verification_submissions_reach_staff_and_decisions_reach_the_applicant(): void
    {
        Storage::fake('private');
        $owner = User::factory()->create();
        $admin = $this->staff();
        $super = $this->staff('super_admin');
        $inactive = $this->staff();
        $inactive->update(['status' => 'suspended']);
        $case = $this->actingAs($owner, 'sanctum')->post('/api/v1/marketplace/verifications', [
            'kind' => 'identity', 'consent' => 1,
            'documents' => [UploadedFile::fake()->createWithContent('id.pdf', "%PDF-1.4\nexample")],
        ], ['Accept' => 'application/json'])->assertCreated()->json('data');

        $this->assertSame(['verification.submitted'], $this->types($admin));
        $this->assertSame(['verification.submitted'], $this->types($super));
        $this->assertSame([], $this->types($inactive), 'inactive staff are not notified');
        $this->assertSame([], $this->types($owner));

        $this->actingAs($admin, 'sanctum')->patchJson("/api/v1/admin/marketplace/verifications/{$case['id']}", [
            'status' => 'rejected', 'reason' => 'The document is unreadable.',
        ])->assertOk();
        $entry = $owner->fresh()->notifications()->firstOrFail()->data;
        $this->assertSame('verification.rejected', $entry['type']);
        $this->assertStringContainsString('The document is unreadable.', $entry['body']);
    }

    public function test_deletion_requests_reach_super_admins_and_the_decision_reaches_the_requester(): void
    {
        $admin = $this->staff();
        $super = $this->staff('super_admin');
        $otherAdmin = $this->staff();
        $property = Property::factory()->create();
        $id = $this->actingAs($admin, 'sanctum')->postJson('/api/v1/admin/deletion-requests', [
            'target_type' => 'property', 'target_key' => $property->public_id, 'reason' => 'Confirmed duplicate test record.',
        ])->assertAccepted()->json('data.public_id');

        $this->assertSame(['moderation.deletion_requested'], $this->types($super));
        $this->assertSame([], $this->types($otherAdmin), 'only super admins can decide deletions');
        $this->assertSame([], $this->types($admin));

        $this->actingAs($super, 'sanctum')->patchJson("/api/v1/admin/deletion-requests/{$id}", ['status' => 'approved'])->assertOk();
        $this->assertSame(['moderation.deletion_approved'], $this->types($admin));
    }

    public function test_organization_staff_hear_when_they_are_invited_or_removed(): void
    {
        $representative = User::factory()->create();
        $employee = User::factory()->create();
        $org = PropertyOrganization::create(['legal_name' => 'Example Owners Ltd', 'representative_id' => $representative->id]);
        $members = "/api/v1/marketplace/organizations/{$org->public_id}/members";

        $this->actingAs($representative, 'sanctum')->postJson($members, ['user_id' => $employee->id])->assertNoContent();
        $this->postJson($members, ['user_id' => $employee->id])->assertNoContent();
        $this->actingAs($employee, 'sanctum')
            ->postJson("/api/v1/marketplace/organization-invitations/{$org->public_id}/accept")->assertNoContent();
        $this->actingAs($representative, 'sanctum')->deleteJson("$members/{$employee->id}")->assertNoContent();
        $this->deleteJson("$members/{$employee->id}")->assertNoContent();

        $this->assertSame(['organization.member_invited', 'organization.member_removed'],
            collect($this->types($employee))->sort()->values()->all(), 'repeats do not notify twice');
        $this->assertSame(['organization.invitation_accepted'], $this->types($representative));
    }

    public function test_reports_reach_staff_but_not_the_reporter(): void
    {
        $admin = $this->staff();
        $reporter = $this->staff();
        $property = Property::factory()->create(['status' => 'approved']);
        $report = "/api/v1/properties/{$property->public_id}/reports";

        $this->actingAs($reporter, 'sanctum')->postJson($report, ['reason' => 'duplicate'])->assertCreated();
        $this->postJson($report, ['reason' => 'duplicate'])->assertOk();

        $this->assertSame(['moderation.report'], $this->types($admin));
        $this->assertSame([], $this->types($reporter));
    }

    public function test_new_lodgings_reach_staff_once_and_decisions_reach_the_host(): void
    {
        config(['marketplace.enforce_verification' => false]);
        $admin = $this->staff();
        $host = User::factory()->create();
        $listing = [
            'title' => 'Owner villa', 'type' => 'villa', 'price_per_night' => '75000',
            'currency' => 'UGX', 'max_guests' => 4, 'total_rooms' => 2,
            'description' => 'A furnished villa', 'city' => 'Kampala', 'country' => 'Uganda',
            'client_request_id' => (string) \Illuminate\Support\Str::uuid(),
        ];
        $id = $this->actingAs($host, 'sanctum')->postJson('/api/v1/host/lodgings', $listing)->assertCreated()->json('data.id');
        $this->postJson('/api/v1/host/lodgings', $listing)->assertSuccessful();
        $this->assertSame(['listing.submitted'], $this->types($admin), 'a retried request does not notify twice');
        $this->assertSame([], $this->types($host));

        $this->actingAs($admin, 'sanctum')->postJson("/api/v1/admin/lodgings/{$id}/reject", ['reason' => 'Add room photos'])->assertOk();
        $approved = Lodging::factory()->create(['host_id' => $host->id, 'status' => 'pending']);
        $this->postJson("/api/v1/admin/lodgings/{$approved->public_id}/approve")->assertOk();

        $this->assertSame(['listing.approved', 'listing.rejected'], collect($this->types($host))->sort()->values()->all());
    }

    public function test_a_moved_lodging_goes_back_to_staff_for_approval(): void
    {
        config(['marketplace.enforce_verification' => true]);
        $admin = $this->staff();
        $host = User::factory()->create();
        $lodging = Lodging::factory()->create(['host_id' => $host->id, 'status' => 'approved', 'city' => 'Kampala']);
        $url = "/api/v1/host/lodgings/{$lodging->public_id}";

        $this->actingAs($host, 'sanctum')->patchJson($url, ['title' => 'Renamed villa'])->assertOk();
        $this->assertSame([], $this->types($admin), 'edits that keep it published need no review');

        $this->patchJson($url, ['city' => 'Entebbe'])->assertOk();
        $this->assertSame('pending', $lodging->fresh()->status);
        $this->assertSame(['listing.resubmitted'], $this->types($admin));
        $entry = $admin->fresh()->notifications()->first()->data;
        $this->assertSame(['kind' => 'lodging_review', 'id' => $lodging->public_id], $entry['target']);
        $this->assertSame([], $this->types($host));
    }

    public function test_a_property_moved_by_a_moderator_reaches_the_other_staff(): void
    {
        $editor = $this->staff();
        $colleague = $this->staff();
        $property = Property::factory()->create(['status' => PropertyStatus::Approved, 'city' => 'Kampala']);

        $this->actingAs($editor, 'sanctum')
            ->patchJson("/api/v1/owner/properties/{$property->public_id}", ['city' => 'Jinja'])->assertOk();

        $this->assertSame(PropertyStatus::Pending, $property->fresh()->status);
        $this->assertSame(['listing.resubmitted'], $this->types($colleague));
        $this->assertSame([], $this->types($editor));
    }
}
