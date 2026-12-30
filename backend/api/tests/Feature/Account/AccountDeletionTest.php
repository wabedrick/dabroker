<?php

namespace Tests\Feature\Account;

use App\Actions\Account\DeleteAccountAction;
use App\Actions\Account\EraseAccountDataAction;
use App\Actions\Account\EraseAccountFilesAction;
use App\Jobs\EraseDeletedAccountFiles;
use App\Mail\AccountDeletedMail;
use App\Models\AccountDeletion;
use App\Models\Auction;
use App\Models\Bid;
use App\Models\Booking;
use App\Models\BookingSettlement;
use App\Models\HostPayoutAccount;
use App\Models\Lodging;
use App\Models\MarketplacePaymentIntent;
use App\Models\MarketplaceVerification;
use App\Models\Property;
use App\Models\PropertyInquiry;
use App\Models\Rating;
use App\Models\User;
use App\Models\UserBlock;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\Queue;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Spatie\Permission\Models\Role;
use Tests\TestCase;

class AccountDeletionTest extends TestCase
{
    use RefreshDatabase;

    private const CONFIRM = ['password' => 'password', 'confirmed' => true];

    private User $user;

    private User $other;

    protected function setUp(): void
    {
        parent::setUp();
        Storage::fake('public');
        Storage::fake('private');
        Mail::fake();
        $this->user = User::factory()->create(['name' => 'Asha Original', 'email' => 'asha@example.test', 'phone' => '+256700111222']);
        $this->other = User::factory()->create();
    }

    public function test_a_person_deletes_their_own_account_and_every_device_is_signed_out(): void
    {
        $phone = $this->user->createToken('phone')->plainTextToken;
        $tablet = $this->user->createToken('tablet')->plainTextToken;
        DB::table('sessions')->insert(['id' => 'browser', 'user_id' => $this->user->id, 'payload' => 'x', 'last_activity' => time()]);

        $this->withToken($phone)->postJson('/api/v1/account/deletion', self::CONFIRM)->assertOk()->assertJsonStructure(['data' => ['reference']]);

        $gone = User::withTrashed()->findOrFail($this->user->id);
        $this->assertTrue($gone->trashed());
        $this->assertSame(['Deleted user', 'deleted', null, null, null, null], [$gone->name, $gone->status, $gone->email, $gone->phone, $gone->bio, $gone->metadata]);
        $this->assertDatabaseMissing('users', ['email' => 'asha@example.test']);
        $this->assertDatabaseCount('personal_access_tokens', 0);
        $this->assertDatabaseMissing('sessions', ['user_id' => $this->user->id]);
        foreach ([$phone, $tablet] as $token) {
            $this->app['auth']->forgetGuards();
            $this->withToken($token)->getJson('/api/v1/profile')->assertUnauthorized();
        }
        $this->postJson('/api/v1/auth/login', ['identifier' => 'asha@example.test', 'password' => 'password'])->assertUnprocessable();
        $this->assertDatabaseHas('account_deletions', ['user_id' => $this->user->id, 'channel' => 'app', 'status' => 'completed']);
        Mail::assertSent(AccountDeletedMail::class, fn ($mail) => $mail->hasTo('asha@example.test'));
        $this->assertNotNull($this->other->fresh());
    }

    public function test_the_same_email_can_register_again(): void
    {
        $this->deleteAccount();
        User::factory()->create(['email' => 'asha@example.test', 'phone' => '+256700111222']);
        $this->assertDatabaseCount('users', 3);
    }

    public function test_deletion_needs_sign_in_the_right_password_and_confirmation(): void
    {
        $this->postJson('/api/v1/account/deletion', self::CONFIRM)->assertUnauthorized();
        $this->actingAs($this->user, 'sanctum');
        $this->postJson('/api/v1/account/deletion', ['password' => 'wrong', 'confirmed' => true])->assertJsonValidationErrors('password');
        $this->postJson('/api/v1/account/deletion', ['password' => 'password'])->assertJsonValidationErrors('confirmed');
        // Naming another account changes nothing: only the signed-in one can go.
        $this->postJson('/api/v1/account/deletion', [...self::CONFIRM, 'user_id' => $this->other->id])->assertOk();
        $this->assertNotNull($this->other->fresh());
        $this->assertNull(User::find($this->user->id));
    }

    public function test_guessing_the_password_is_limited(): void
    {
        $this->actingAs($this->user, 'sanctum');
        foreach (range(1, 5) as $ignored) {
            $this->postJson('/api/v1/account/deletion', ['password' => 'wrong', 'confirmed' => true])->assertUnprocessable();
        }
        $this->postJson('/api/v1/account/deletion', self::CONFIRM)->assertTooManyRequests();
        $this->assertNotNull($this->user->fresh());
    }

    public function test_listings_photos_documents_and_personal_records_are_erased(): void
    {
        $property = Property::factory()->create(['owner_id' => $this->user->id, 'title' => 'Asha family home', 'address' => 'Plot 5', 'status' => 'approved']);
        $lodging = Lodging::factory()->create(['host_id' => $this->user->id, 'title' => 'Asha guest house']);
        foreach ([[$property, 'gallery'], [$lodging, 'gallery'], [$this->user, 'avatar']] as [$model, $collection]) {
            $model->addMedia(UploadedFile::fake()->image('a.jpg'))->toMediaCollection($collection);
        }
        Storage::disk('private')->put('evidence/id.bin', 'secret');
        $case = MarketplaceVerification::create(['kind' => 'identity', 'submitted_by' => $this->user->id, 'status' => 'approved',
            'notes' => 'National ID CM123', 'subject_fingerprint' => 'abc', 'reviewed_at' => now()]);
        DB::table('marketplace_evidence')->insert(['public_id' => Str::uuid(), 'verification_id' => $case->id, 'disk' => 'private',
            'path' => 'evidence/id.bin', 'content_type' => 'image/png', 'created_at' => now(), 'updated_at' => now()]);
        HostPayoutAccount::create(['user_id' => $this->user->id, 'method' => 'mobile_money', 'provider' => 'MTN', 'account_name' => 'Asha', 'account_number' => '0700111222']);
        DB::table('property_favorites')->insert(['public_id' => Str::uuid(), 'user_id' => $this->other->id, 'property_id' => $property->id,
            'owner_id' => $this->user->id, 'created_at' => now(), 'updated_at' => now()]);
        UserBlock::create(['blocker_id' => $this->user->id, 'blocked_id' => $this->other->id]);
        $this->user->ratings()->create(['user_id' => $this->other->id, 'rating' => 2, 'review' => 'About Asha']);
        $lodging->ratings()->create(['user_id' => $this->other->id, 'rating' => 5]);
        Rating::create(['user_id' => $this->user->id, 'rateable_type' => User::class, 'rateable_id' => $this->other->id, 'rating' => 4, 'review' => 'By Asha']);
        DB::table('notifications')->insert(['id' => Str::uuid(), 'type' => 'x', 'notifiable_type' => User::class, 'notifiable_id' => $this->user->id, 'data' => '{}']);
        $this->assertCount(3, Storage::disk('public')->allFiles());

        $this->deleteAccount();

        $this->assertSame([], Storage::disk('public')->allFiles());
        $this->assertSame([], Storage::disk('private')->allFiles());
        foreach (['media', 'marketplace_evidence', 'host_payout_accounts', 'property_favorites', 'user_blocks', 'ratings', 'account_deletion_files'] as $table) {
            $this->assertDatabaseCount($table, 0);
        }
        $this->assertDatabaseMissing('notifications', ['notifiable_id' => $this->user->id]);
        $this->assertSoftDeleted('properties', ['id' => $property->id, 'title' => 'Deleted listing', 'address' => null, 'description' => null]);
        $this->assertSoftDeleted('lodgings', ['id' => $lodging->id, 'title' => 'Deleted listing', 'address' => null]);
        $this->assertDatabaseHas('marketplace_verifications', ['id' => $case->id, 'status' => 'expired', 'notes' => null, 'subject_fingerprint' => null]);
        $this->getJson("/api/v1/properties/{$property->public_id}")->assertNotFound();
    }

    public function test_the_other_person_keeps_their_side_of_a_conversation(): void
    {
        $property = Property::factory()->create(['owner_id' => $this->other->id, 'status' => 'approved']);
        $inquiry = PropertyInquiry::create(['property_id' => $property->id, 'owner_id' => $this->other->id, 'sender_id' => $this->user->id,
            'message' => 'Call me on 0700111222', 'contact_method' => 'app']);
        $inquiry->messages()->create(['sender_id' => $this->user->id, 'message' => 'Call me on 0700111222']);
        $inquiry->messages()->create(['sender_id' => $this->other->id, 'message' => 'I will.']);

        $this->deleteAccount();

        $this->actingAs($this->other, 'sanctum')->getJson("/api/v1/inquiries/{$inquiry->public_id}")->assertOk()
            ->assertJsonPath('data.message', EraseAccountDataAction::REMOVED_TEXT)
            ->assertJsonPath('data.messages.0.message', EraseAccountDataAction::REMOVED_TEXT)
            ->assertJsonPath('data.messages.0.sender.name', 'Deleted user')
            ->assertJsonPath('data.messages.1.message', 'I will.');
    }

    public function test_open_bookings_are_cancelled_and_finished_stays_stay_on_record_without_personal_details(): void
    {
        $lodging = Lodging::factory()->create(['host_id' => $this->other->id]);
        $future = Booking::factory()->create(['user_id' => $this->user->id, 'lodging_id' => $lodging->id, 'status' => 'confirmed',
            'check_in' => now()->addWeek(), 'check_out' => now()->addWeeks(2), 'notes' => 'Allergic to nuts']);
        $past = $this->paidStay($this->user, $lodging, ['payout_status' => 'sent', 'payout_sent_at' => now(), 'refund_status' => 'none']);

        $this->deleteAccount();

        $this->assertDatabaseHas('bookings', ['id' => $future->id, 'status' => 'cancelled', 'cancelled_by' => 'guest', 'notes' => null]);
        $this->assertSame('booking.cancelled_by_guest', $this->other->notifications()->sole()->data['type']);
        $this->assertDatabaseHas('booking_settlements', ['booking_id' => $past->id, 'paid_minor' => 100000]);
        $this->actingAs($this->other, 'sanctum')->getJson("/api/v1/bookings/{$past->public_id}")->assertOk()
            ->assertJsonPath('data.user.name', 'Deleted user')->assertJsonPath('data.user.email', null);
    }

    public function test_unsettled_money_and_live_auctions_must_be_finished_first(): void
    {
        $lodging = Lodging::factory()->create(['host_id' => $this->other->id]);
        $stay = $this->paidStay($this->user, $lodging, ['payout_status' => 'pending', 'refund_status' => 'none']);
        foreach ([$this->user, $this->other] as $person) {
            $this->actingAs($person, 'sanctum');
            $this->getJson('/api/v1/account/deletion')->assertOk()->assertJsonPath('data.can_delete', false)->assertJsonCount(1, 'data.blockers');
            $this->postJson('/api/v1/account/deletion', self::CONFIRM)->assertConflict();
            $this->assertNotNull($person->fresh()->email);
        }
        BookingSettlement::where('booking_id', $stay->id)->update(['payout_status' => 'sent']);

        $property = Property::factory()->create(['owner_id' => $this->other->id, 'status' => 'approved']);
        $auction = Auction::create(['property_id' => $property->id, 'seller_id' => $this->other->id, 'start_time' => now()->subHour(),
            'end_time' => now()->addHour(), 'starting_price' => 100, 'status' => 'active']);
        Bid::create(['auction_id' => $auction->id, 'user_id' => $this->user->id, 'amount' => 200, 'ip_address' => '1.2.3.4']);
        foreach ([$this->user, $this->other] as $person) {
            $this->actingAs($person, 'sanctum')->postJson('/api/v1/account/deletion', self::CONFIRM)->assertConflict();
        }
        $auction->update(['status' => 'completed']);
        $this->deleteAccount();
        $this->assertDatabaseHas('bids', ['user_id' => $this->user->id, 'amount' => 200, 'ip_address' => null]);
    }

    public function test_administrators_must_give_up_their_role_first(): void
    {
        $this->user->assignRole(Role::findOrCreate('super_admin', 'web'));
        $this->actingAs($this->user, 'sanctum')->postJson('/api/v1/account/deletion', self::CONFIRM)->assertConflict();
        $this->assertNotNull($this->user->fresh());
    }

    public function test_a_repeated_request_erases_nothing_twice(): void
    {
        $this->deleteAccount();
        $first = AccountDeletion::sole();
        $again = resolve(DeleteAccountAction::class)(User::withTrashed()->findOrFail($this->user->id), 'website');
        $this->assertTrue($again->is($first));
        $this->assertSame('app', AccountDeletion::sole()->channel);
        Mail::assertSentCount(1);
    }

    public function test_a_database_failure_leaves_the_account_and_its_files_untouched(): void
    {
        $this->user->addMedia(UploadedFile::fake()->image('a.jpg'))->toMediaCollection('avatar');
        $property = Property::factory()->create(['owner_id' => $this->user->id, 'title' => 'Asha family home']);
        // Fails at the very last step, after everything else was erased.
        User::deleting(fn () => throw new \RuntimeException('Database went away'));

        $this->actingAs($this->user, 'sanctum')->postJson('/api/v1/account/deletion', self::CONFIRM)->assertServerError();

        $this->assertDatabaseHas('users', ['id' => $this->user->id, 'email' => 'asha@example.test', 'status' => 'active', 'deleted_at' => null]);
        $this->assertDatabaseHas('properties', ['id' => $property->id, 'title' => 'Asha family home', 'deleted_at' => null]);
        $this->assertCount(1, Storage::disk('public')->allFiles());
        $this->assertDatabaseCount('account_deletions', 0);
        Mail::assertNothingSent();
        User::flushEventListeners();
        (new \ReflectionProperty(Model::class, 'booted'))->setValue(null, []);
    }

    public function test_files_are_removed_later_when_storage_is_down(): void
    {
        $this->user->addMedia(UploadedFile::fake()->image('a.jpg'))->toMediaCollection('avatar');
        Queue::fake();
        $this->deleteAccount();
        Queue::assertPushed(EraseDeletedAccountFiles::class);
        $deletion = AccountDeletion::sole();
        $file = $deletion->files()->sole();
        $path = $file->path;
        $file->update(['disk' => 'storage-that-is-down']);

        $this->assertFalse(resolve(EraseAccountFilesAction::class)($deletion));
        $this->artisan('privacy:maintain')->assertFailed();
        $this->assertSame([2, 'files_pending'], [$file->fresh()->attempts, $deletion->fresh()->status]);
        Storage::disk('public')->assertExists($path);

        $file->update(['disk' => 'public']);
        $this->artisan('privacy:maintain')->assertSuccessful();
        Storage::disk('public')->assertMissing($path);
        $this->assertSame('completed', $deletion->fresh()->status);
    }

    private function deleteAccount(): void
    {
        $this->actingAs($this->user, 'sanctum')->postJson('/api/v1/account/deletion', self::CONFIRM)->assertOk();
    }

    private function paidStay(User $guest, Lodging $lodging, array $settlement): Booking
    {
        $booking = Booking::factory()->create(['user_id' => $guest->id, 'lodging_id' => $lodging->id, 'status' => 'completed',
            'check_in' => now()->subDays(9), 'check_out' => now()->subDays(7)]);
        $payment = MarketplacePaymentIntent::create(['user_id' => $guest->id, 'booking_id' => $booking->id, 'idempotency_key' => Str::uuid(),
            'provider' => 'flutterwave', 'amount_minor' => 100000, 'currency' => 'UGX', 'status' => 'paid', 'purpose' => 'booking']);
        BookingSettlement::create(['booking_id' => $booking->id, 'payment_id' => $payment->id, 'currency' => 'UGX', 'paid_minor' => 100000,
            'payout_minor' => 100000, 'payout_due_at' => now(), ...$settlement]);

        return $booking;
    }

    public function test_support_erases_an_account_only_with_the_right_address_and_a_confirmation(): void
    {
        $command = ['id' => $this->user->id, '--email' => 'ASHA@example.test'];
        $this->artisan('account:erase', [...$command, '--email' => 'other@example.test'])->assertFailed();
        $this->artisan('account:erase', ['id' => $this->user->id])->assertFailed();
        $question = 'This cannot be undone. Have you checked that the account holder is asking?';
        $this->artisan('account:erase', $command)->expectsConfirmation($question)->assertFailed();
        $this->assertSame('Asha Original', $this->user->fresh()->name);

        // Staff may have hidden the account first. It is still erased.
        $this->user->delete();
        $this->artisan('account:erase', $command)->expectsConfirmation($question, 'yes')->assertSuccessful();
        $this->assertDatabaseHas('account_deletions', ['user_id' => $this->user->id, 'channel' => 'support']);
        $this->assertDatabaseMissing('users', ['email' => 'asha@example.test']);
        $this->assertDatabaseMissing('users', ['name' => 'Asha Original']);
        Mail::assertSent(AccountDeletedMail::class);
    }

    public function test_support_cannot_erase_an_account_that_still_has_a_role_or_commitments(): void
    {
        Role::findOrCreate('admin', 'web');
        $this->user->assignRole('admin');
        $this->artisan('account:erase', ['id' => $this->user->id, '--email' => $this->user->email])
            ->expectsConfirmation('This cannot be undone. Have you checked that the account holder is asking?', 'yes')->assertFailed();
        $this->assertDatabaseCount('account_deletions', 0);
    }
}
