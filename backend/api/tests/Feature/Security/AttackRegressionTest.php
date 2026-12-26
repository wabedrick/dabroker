<?php

namespace Tests\Feature\Security;

use App\Events\AuctionUpdated;
use App\Events\BidPlaced;
use App\Mail\OtpMail;
use App\Models\Auction;
use App\Models\Booking;
use App\Models\Lodging;
use App\Models\ModerationLog;
use App\Models\Property;
use App\Models\PropertyInquiry;
use App\Models\User;
use App\Notifications\PropertyInquiryReplyNotification;
use App\Services\ListingPhotoStorage;
use App\Services\OtpService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Facades\Storage;
use Illuminate\Testing\TestResponse;
use PHPUnit\Framework\Attributes\DataProvider;
use Spatie\Permission\Models\Role;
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

    public function test_email_and_phone_guesses_count_against_one_account(): void
    {
        $user = User::factory()->create(['phone' => '+256700000001', 'password' => 'right-password']);
        for ($i = 0; $i < 10; $i++) {
            $this->signIn($i % 2 ? $user->email : $user->phone, 'wrong-password')->assertUnprocessable();
        }
        foreach ([$user->email, $user->phone] as $identifier) {
            $this->signIn($identifier, 'right-password')->assertTooManyRequests();
        }
        // An unknown name locks the same way, so locking reveals nothing.
        for ($i = 0; $i < 10; $i++) {
            $this->signIn('nobody@example.com', 'x')->assertUnprocessable();
        }
        $this->signIn('nobody@example.com', 'x')->assertTooManyRequests();
    }

    public function test_a_faked_forwarded_address_does_not_avoid_the_rate_limit(): void
    {
        for ($i = 0; $i < 6; $i++) {
            $response = $this->postJson('/api/v1/auth/login', ['identifier' => "person{$i}@example.com", 'password' => 'x'],
                ['X-Forwarded-For' => "203.0.113.{$i}"]);
        }
        $response->assertTooManyRequests();
    }

    /** @return array<string, array{string}> */
    public static function staffRoles(): array
    {
        return ['admin' => ['admin'], 'super admin' => ['super_admin']];
    }

    #[DataProvider('staffRoles')]
    public function test_an_administrators_password_alone_does_not_sign_in(string $role): void
    {
        Mail::fake();
        $admin = $this->administrator($role);

        $this->signIn($admin->email, 'right-password')->assertUnprocessable()
            ->assertJsonPath('errors.otp.0', 'LOGIN_CODE_REQUIRED')->assertJsonMissingPath('data');
        $code = null;
        Mail::assertSent(OtpMail::class, function (OtpMail $mail) use (&$code, $admin): bool {
            $code = $mail->code;
            $this->assertStringContainsString('sign in to your administrator account', $mail->render());

            return $mail->hasTo($admin->email);
        });
        $wrong = $code === '111111' ? '222222' : '111111';
        $this->signIn($admin->email, 'right-password', $wrong)->assertUnprocessable()->assertJsonValidationErrors('otp');
        $this->signIn($admin->email, 'wrong-password', $code)->assertUnprocessable()->assertJsonValidationErrors('identifier');
        $this->assertDatabaseCount('personal_access_tokens', 0);

        $this->assertNotEmpty($this->signIn($admin->email, 'right-password', $code)->assertOk()->json('data.token'));
        $this->signIn($admin->email, 'right-password', $code)->assertUnprocessable();
    }

    public function test_strangers_cannot_request_or_use_up_administrator_codes(): void
    {
        Mail::fake();
        $admin = $this->administrator();
        foreach (['resend', 'verify'] as $endpoint) {
            $this->fromNewAddress()->postJson("/api/v1/auth/email/{$endpoint}",
                ['identifier' => $admin->email, 'purpose' => 'admin_login', 'otp' => '000000'])
                ->assertUnprocessable()->assertJsonValidationErrors('purpose');
        }
        $this->signIn($admin->email, 'wrong-password')->assertUnprocessable();
        Mail::assertNothingSent();
    }

    public function test_other_accounts_and_the_mail_outage_switch_need_no_code(): void
    {
        Mail::fake();
        $this->signIn(User::factory()->create(['password' => 'right-password'])->email, 'right-password')->assertOk();
        config(['otp.admin_login_code' => false]);
        $this->signIn($this->administrator()->email, 'right-password')->assertOk();
        Mail::assertNothingSent();
    }

    public function test_booking_chat_hides_commission_and_staff_notes(): void
    {
        $lodging = Lodging::factory()->create(['rejection_reason' => 'STAFF NOTE', 'metadata' => ['secret' => 'PRIVATE'], 'address' => 'Exact street']);
        $booking = Booking::factory()->create(['lodging_id' => $lodging->id, 'commission_basis_points' => 1234, 'commission_amount' => 98765]);

        $response = $this->actingAs($booking->user, 'sanctum')->getJson("/api/v1/bookings/{$booking->public_id}/inquiry")->assertOk()
            ->assertJsonPath('data.booking.public_id', $booking->public_id)
            ->assertJsonPath('data.booking.lodging.title', $lodging->title)
            ->assertJsonPath('data.messages', []);
        foreach (['commission', '98765', 'STAFF NOTE', 'PRIVATE', 'Exact street'] as $private) {
            $this->assertStringNotContainsString($private, $response->getContent());
        }
    }

    public function test_a_list_as_a_rating_id_is_refused(): void
    {
        foreach (['user', 'lodging'] as $type) {
            $this->getJson("/api/v1/ratings?rateable_type={$type}&rateable_id[]=1&rateable_id[]=2")
                ->assertUnprocessable()->assertJsonValidationErrors('rateable_id');
            $this->actingAs(User::factory()->create(), 'sanctum')
                ->postJson('/api/v1/ratings', ['rateable_type' => $type, 'rateable_id' => [1, 2], 'rating' => 5])
                ->assertUnprocessable()->assertJsonValidationErrors('rateable_id');
        }
    }

    public function test_staff_hear_when_a_listing_they_approved_is_rewritten(): void
    {
        $admin = $this->administrator();
        $host = User::factory()->create();
        $lodging = Lodging::factory()->create(['host_id' => $host->id, 'status' => 'approved',
            'approved_by' => $admin->id, 'title' => 'Lake villa', 'price_per_night' => 100000]);
        $url = "/api/v1/host/lodgings/{$lodging->public_id}";
        $this->actingAs($host, 'sanctum');

        $this->patchJson($url, ['price_per_night' => 120000])->assertOk();
        $this->assertSame(0, $admin->notifications()->count(), 'an ordinary price change is not reported');

        $this->patchJson($url, ['title' => 'Something else'])->assertOk();
        $this->patchJson($url, ['price_per_night' => 1000])->assertOk();
        $this->assertSame('approved', $lodging->fresh()->status);
        $notice = $admin->notifications()->sole();
        $this->assertSame('listing.edited', $notice->data['type']);
        $this->assertSame(['kind' => 'lodging_review', 'id' => $lodging->public_id], $notice->data['target']);
        $logs = ModerationLog::where('action', 'edited_after_approval')->orderBy('id')->get();
        $this->assertSame(['title' => 'Lake villa'], $logs[0]->old_values);
        $this->assertSame(['title' => 'Something else'], $logs[0]->new_values);
        $this->assertCount(2, $logs, 'every edit is logged, even while a notice is unread');

        $notice->markAsRead();
        $this->patchJson($url, ['description' => 'Pay me outside the app'])->assertOk();
        $this->assertSame(2, $admin->notifications()->count());
    }

    public function test_rewrites_and_new_photos_of_an_approved_property_are_reported(): void
    {
        Storage::fake('public');
        $admin = $this->administrator();
        $property = Property::factory()->create(['status' => 'approved', 'approved_by' => $admin->id]);
        $automatic = Property::factory()->create(['status' => 'approved', 'approved_by' => null, 'owner_id' => $property->owner_id]);
        $this->verifyPropertyOwner($property->owner);
        $this->actingAs($property->owner, 'sanctum');
        foreach ([$property, $automatic] as $listing) {
            $this->patchJson("/api/v1/owner/properties/{$listing->public_id}", ['title' => 'Rewritten'])->assertOk();
            $this->postJson("/api/v1/owner/properties/{$listing->public_id}/media",
                ['file' => UploadedFile::fake()->image('new.jpg', 16, 8)])->assertCreated();
        }
        $logs = ModerationLog::where('action', 'edited_after_approval')->orderBy('id')->get();
        $this->assertSame([$property->id, $property->id], $logs->pluck('moderatable_id')->all());
        $this->assertArrayHasKey('photo_added', $logs[1]->new_values);
        $this->assertSame(1, $admin->notifications()->count());
    }

    public function test_older_photos_can_be_cleaned_of_hidden_data(): void
    {
        Storage::fake('public');
        $disk = Storage::disk('public');
        $property = Property::factory()->create();
        $old = $property->addMedia(UploadedFile::fake()->createWithContent('old.jpg', $this->photoSmallerThanItsWebp()))
            ->withCustomProperties(['caption' => 'Garden'])->toMediaCollection('gallery');
        $clean = app(ListingPhotoStorage::class)->store($property, UploadedFile::fake()->image('clean.jpg', 16, 8));
        $damaged = $property->addMedia(UploadedFile::fake()->createWithContent('bad.jpg', substr($this->photoSmallerThanItsWebp(), 0, 60)))
            ->toMediaCollection('gallery');
        $oldPath = $old->getPathRelativeToRoot();
        $damagedPath = $damaged->getPathRelativeToRoot();

        $this->artisan('media:clean-listing-photos', ['--id' => [$old->id], '--dry-run' => true])->assertSuccessful();
        $this->assertStringContainsString('GPS-SECRET', $disk->get($oldPath));

        $this->artisan('media:clean-listing-photos')->assertFailed();
        $photo = $old->fresh();
        $bytes = $disk->get($photo->getPathRelativeToRoot());
        $this->assertStringNotContainsString('GPS-SECRET', $bytes);
        $this->assertSame(['image/webp', strlen($bytes), 'Garden', $old->uuid],
            [$photo->mime_type, $photo->size, $photo->getCustomProperty('caption'), $photo->uuid]);
        $disk->assertMissing($oldPath);
        $this->assertSame($clean->file_name, $clean->fresh()->file_name, 'a clean photo is left alone');
        $disk->assertExists($damagedPath);
        $this->assertSame($damaged->file_name, $damaged->fresh()->file_name);

        $this->artisan('media:clean-listing-photos', ['--id' => [$old->id]])->assertSuccessful();
        $this->assertSame($photo->file_name, $old->fresh()->file_name);
    }

    private function signIn(string $identifier, string $password, ?string $code = null): TestResponse
    {
        return $this->fromNewAddress()->postJson('/api/v1/auth/login', array_filter(
            ['identifier' => $identifier, 'password' => $password, 'otp' => $code], fn ($value) => $value !== null));
    }

    private function administrator(string $role = 'super_admin'): User
    {
        Role::findOrCreate($role, 'web');

        return User::factory()->create(['password' => 'right-password'])->assignRole($role);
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
