<?php

namespace Tests\Feature\Security;

use App\Events\AuctionUpdated;
use App\Events\BidPlaced;
use App\Mail\OtpMail;
use App\Models\Auction;
use App\Models\Lodging;
use App\Models\Property;
use App\Models\PropertyInquiry;
use App\Models\User;
use App\Notifications\PropertyInquiryReplyNotification;
use App\Services\OtpService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Facades\Storage;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\Concerns\VerifiesPropertyOwners;
use Tests\TestCase;

/** Attacks that worked in the December 2026 penetration test, kept as tests so they stay closed. */
class AttackRegressionTest extends TestCase
{
    use RefreshDatabase, VerifiesPropertyOwners;

    private int $address = 0;

    /** Each call comes from a new address, as an attacker with a botnet would. */
    private function fromNewAddress(): static
    {
        $this->address++;

        return $this->withServerVariables(['REMOTE_ADDR' => '10.0.'.intdiv($this->address, 250).'.'.($this->address % 250 + 1)]);
    }

    private function guess(User $user, string $code): int
    {
        return $this->fromNewAddress()->postJson('/api/v1/auth/password/reset', [
            'identifier' => $user->email, 'otp' => $code,
            'password' => 'new-password-1', 'password_confirmation' => 'new-password-1',
        ])->status();
    }

    public function test_reset_emails_to_one_account_are_capped_from_any_address(): void
    {
        Mail::fake();
        $user = User::factory()->create(['phone' => '+256700000001']);
        for ($i = 0; $i < 5; $i++) {
            $this->fromNewAddress()->postJson('/api/v1/auth/password/forgot', ['identifier' => $user->email])->assertOk();
        }
        // The phone number reaches the same account, so it shares the limit.
        foreach ([$user->email, $user->phone] as $identifier) {
            $this->fromNewAddress()->postJson('/api/v1/auth/password/forgot', ['identifier' => $identifier])
                ->assertTooManyRequests()->assertHeader('Retry-After');
        }
        Mail::assertSent(OtpMail::class, 5);

        $this->fromNewAddress()->postJson('/api/v1/auth/password/forgot', ['identifier' => User::factory()->create()->email])->assertOk();
        $this->travel(61)->minutes();
        $this->fromNewAddress()->postJson('/api/v1/auth/password/forgot', ['identifier' => $user->email])->assertOk();
    }

    public function test_new_codes_do_not_buy_unlimited_guesses(): void
    {
        Mail::fake();
        $user = User::factory()->create();
        $otp = app(OtpService::class);
        for ($round = 0; $round < 4; $round++) {
            $otp->send($user->email, 'password_reset');
            for ($i = 0; $i < 5; $i++) {
                $this->assertSame(422, $this->guess($user, '000000'));
            }
        }
        $code = $otp->send($user->email, 'password_reset');
        $this->assertSame(429, $this->guess($user, $code), 'Even the right code is refused once the daily limit is reached.');

        $this->travel(25)->hours();
        $code = $otp->send($user->email, 'password_reset');
        $this->assertSame(200, $this->guess($user, $code));
    }

    public function test_guesses_without_a_live_code_do_not_lock_the_owner_out(): void
    {
        Mail::fake();
        $user = User::factory()->create();
        for ($i = 0; $i < 25; $i++) {
            $this->assertSame(422, $this->guess($user, '000000'));
        }
        $this->assertSame(200, $this->guess($user, app(OtpService::class)->send($user->email, 'password_reset')));
    }

    public function test_messages_cannot_add_links_or_images_to_our_emails(): void
    {
        config(['app.frontend_url' => 'https://app.dabroker.example']);
        $property = Property::factory()->create(['title' => '[Title](https://evil.example/t)']);
        $sender = User::factory()->create();
        $inquiry = $this->inquiry($property, $sender);
        $message = $inquiry->messages()->create(['sender_id' => $sender->id,
            'message' => 'Hi [Confirm your account](https://evil.example/a) ![x](https://evil.example/b.png) \[c](https://evil.example/c)']);

        $html = (string) (new PropertyInquiryReplyNotification($inquiry->load('property'), $message->load('sender')))
            ->toMail($property->owner)->render();

        $this->assertDoesNotMatchRegularExpression('#(href|src)="https://evil#', $html);
        $this->assertStringContainsString('[Confirm your account]', $html);
        $this->assertStringContainsString('href="https://app.dabroker.example/inquiries/'.$inquiry->public_id.'"', $html);
    }

    /** @return array<string, array{string, string, array<string, mixed>}> */
    public static function changesDuringAnAuction(): array
    {
        return [
            'currency' => ['patchJson', '', ['currency' => 'USD']],
            'pausing' => ['patchJson', '', ['is_available' => false]],
            'deleting' => ['deleteJson', '', []],
            'adding a photo' => ['postJson', '/media', []],
            'adding a room' => ['postJson', '/rooms', ['name' => 'Room', 'price' => 1]],
        ];
    }

    #[DataProvider('changesDuringAnAuction')]
    public function test_owner_cannot_change_a_property_during_its_auction(string $method, string $suffix, array $data): void
    {
        $auction = $this->auction();
        $property = $auction->property;
        $path = "/api/v1/owner/properties/{$property->public_id}{$suffix}";

        $this->actingAs($property->owner, 'sanctum')->{$method}($path, $data)->assertConflict();
        $this->assertSame('UGX', $property->fresh()->currency);
        $this->assertTrue($property->fresh()->is_available);
        $this->assertNotSoftDeleted($property);
        // Someone else still gets the usual refusal, not news about the auction.
        $this->assertNotSame(409, $this->actingAs(User::factory()->create(), 'sanctum')->{$method}($path, $data)->status());
    }

    public function test_property_can_be_changed_before_and_after_its_auction(): void
    {
        $auction = $this->auction(['status' => 'scheduled', 'start_time' => now()->addHour(), 'end_time' => now()->addHours(2)]);
        $property = $auction->property;
        $this->verifyPropertyOwner($property->owner);
        $path = "/api/v1/owner/properties/{$property->public_id}";
        $this->actingAs($property->owner, 'sanctum')->patchJson($path, ['title' => 'Before'])->assertOk();
        $this->travel(90)->minutes();
        // The scheduler has not marked it active yet, but it has started.
        $this->patchJson($path, ['title' => 'During'])->assertConflict();
        $this->travel(1)->hours();
        $this->patchJson($path, ['title' => 'After'])->assertOk();
    }

    public function test_an_absurd_bid_cannot_shut_out_other_bidders(): void
    {
        $auction = $this->auction();
        $path = "/api/v1/auctions/{$auction->public_id}/bid";
        $this->actingAs(User::factory()->create(), 'sanctum');
        $this->postJson($path, ['amount' => '9999999999999.99'])->assertUnprocessable()->assertJsonPath('maximum_bid', '1010000.00');
        $this->postJson($path, ['amount' => 1010000])->assertCreated();
        // A bidder's own bids do not raise their limit, so nobody can climb there alone.
        $this->postJson($path, ['amount' => 1011000])->assertUnprocessable();
        $this->actingAs(User::factory()->create(), 'sanctum')->postJson($path, ['amount' => 1011000])->assertCreated();
    }

    public function test_public_photos_never_keep_hidden_data_from_the_original(): void
    {
        if (! function_exists('imagewebp')) {
            $this->markTestSkipped('Photo processing needs the GD extension with WebP.');
        }
        Storage::fake('public');
        config(['photos.disk' => 'public']);
        $lodging = Lodging::factory()->create();

        $this->actingAs($lodging->host, 'sanctum')->postJson("/api/v1/host/lodgings/{$lodging->public_id}/media",
            ['file' => UploadedFile::fake()->createWithContent('home.jpg', $this->photoSmallerThanItsWebp())])->assertCreated();

        $file = Storage::disk('public')->allFiles();
        $this->assertCount(1, $file);
        $this->assertStringNotContainsString('GPS-SECRET', Storage::disk('public')->get($file[0]));
    }

    public function test_availability_ranges_are_capped(): void
    {
        $lodging = Lodging::factory()->create();
        $path = "/api/v1/host/lodgings/{$lodging->public_id}/availability";
        $this->actingAs($lodging->host, 'sanctum');
        $range = ['start_date' => '2030-01-01', 'end_date' => '2040-01-01'];
        $this->getJson($path.'?'.http_build_query($range))->assertUnprocessable()->assertJsonValidationErrors('end_date');
        $this->putJson($path, $range + ['is_available' => false])->assertUnprocessable()->assertJsonValidationErrors('end_date');
        $this->assertDatabaseCount('lodging_availability', 0);
        $this->getJson($path)->assertOk();
        $this->getJson($path.'?start_date=nonsense')->assertUnprocessable();
        $this->getJson($path.'?start_date=2030-01-01&end_date=2030-01-31')->assertOk()->assertJsonCount(31, 'data');
    }

    public function test_page_size_and_message_attachments_are_capped(): void
    {
        $sender = User::factory()->create();
        $inquiry = $this->inquiry(Property::factory()->create(), $sender);
        $this->actingAs($sender, 'sanctum');
        foreach (['inquiries', 'owner/inquiries', 'owner/interested-buyers', 'favorites/properties'] as $list) {
            $this->getJson("/api/v1/{$list}?per_page=1000000")->assertOk()->assertJsonPath('meta.per_page', 100);
            $this->getJson("/api/v1/{$list}?per_page=-1")->assertOk()->assertJsonPath('meta.per_page', 1);
        }
        $path = "/api/v1/inquiries/{$inquiry->public_id}/messages";
        $this->postJson($path, ['message' => 'Hi', 'metadata' => ['x' => str_repeat('A', 20000)]])
            ->assertUnprocessable()->assertJsonValidationErrors('metadata');
        $this->postJson($path, ['message' => 'Hi', 'metadata' => ['type' => 'site_visit']])->assertCreated();
    }

    public function test_listing_management_is_rate_limited_per_account(): void
    {
        config(['marketplace.manage_writes_per_minute' => 2, 'marketplace.manage_reads_per_minute' => 3]);
        $lodging = Lodging::factory()->create();
        $path = "/api/v1/host/lodgings/{$lodging->public_id}";
        $this->actingAs($lodging->host, 'sanctum');
        $this->patchJson($path, ['title' => 'One'])->assertOk();
        $this->patchJson($path, ['title' => 'Two'])->assertOk();
        $this->patchJson($path, ['title' => 'Three'])->assertTooManyRequests();
        $this->getJson($path)->assertOk();
    }

    public function test_owner_cannot_choose_the_publication_date(): void
    {
        $property = Property::factory()->create(['status' => 'pending', 'published_at' => null]);
        $this->actingAs($property->owner, 'sanctum')
            ->patchJson("/api/v1/owner/properties/{$property->public_id}", ['published_at' => '2099-01-01', 'title' => 'New title'])->assertOk();
        $this->assertSame('New title', $property->fresh()->title);
        $this->assertNull($property->fresh()->published_at);
    }

    public function test_listings_already_pinned_with_a_future_date_are_repaired(): void
    {
        $approved = now()->subWeek()->startOfSecond();
        $pinned = Property::factory()->create(['published_at' => now()->addYears(5), 'approved_at' => $approved]);
        $normal = Property::factory()->create(['published_at' => now()->subDay()->startOfSecond()]);
        $before = $normal->published_at;

        (require database_path('migrations/2026_12_26_000002_repair_future_property_publication_dates.php'))->up();

        $this->assertTrue($pinned->fresh()->published_at->equalTo($approved));
        $this->assertTrue($normal->fresh()->published_at->equalTo($before));
    }

    /** @param  array<string, mixed>  $attributes */
    private function auction(array $attributes = []): Auction
    {
        Event::fake([BidPlaced::class, AuctionUpdated::class]);
        Notification::fake();
        $property = Property::factory()->create(['status' => 'approved', 'is_available' => true,
            'currency' => 'UGX', 'price' => 90000, 'type' => 'house']);

        return Auction::create([
            'property_id' => $property->id, 'seller_id' => $property->owner_id, 'starting_price' => 100000,
            'start_time' => now()->subHour(), 'end_time' => now()->addHour(), 'status' => 'active', ...$attributes,
        ]);
    }

    private function inquiry(Property $property, User $sender): PropertyInquiry
    {
        return PropertyInquiry::create(['property_id' => $property->id, 'owner_id' => $property->owner_id, 'sender_id' => $sender->id,
            'status' => 'open', 'contact_method' => 'app', 'message' => 'Hello']);
    }

    /** A heavily compressed JPEG with hidden data, which WebP cannot make smaller. */
    private function photoSmallerThanItsWebp(): string
    {
        mt_srand(1);
        $image = imagecreatetruecolor(200, 200);
        for ($x = 0; $x < 200; $x++) {
            for ($y = 0; $y < 200; $y++) {
                imagesetpixel($image, $x, $y, mt_rand(0, 0xFFFFFF));
            }
        }
        ob_start();
        imagejpeg($image, null, 15);
        $jpeg = (string) ob_get_clean();
        $hidden = "Exif\0\0GPS-SECRET-0.3476,32.5825";

        return substr($jpeg, 0, 2)."\xFF\xE1".pack('n', strlen($hidden) + 2).$hidden.substr($jpeg, 2);
    }
}
