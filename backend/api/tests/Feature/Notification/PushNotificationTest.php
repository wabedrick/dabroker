<?php

namespace Tests\Feature\Notification;

use App\Jobs\SendPushNotification;
use App\Models\User;
use App\Notifications\AccountNotification;
use App\Services\Push\FirebasePushSender;
use App\Services\Push\PushResult;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\Client\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Queue;
use RuntimeException;
use Tests\TestCase;

class PushNotificationTest extends TestCase
{
    use RefreshDatabase;

    private const FCM = 'fcm.googleapis.com/v1/projects/dabroker-test/messages:send';

    private string $keyFile;

    protected function setUp(): void
    {
        parent::setUp();
        // A stand-in key file; the access token is pre-cached, so no request
        // ever reaches Google.
        $this->keyFile = tempnam(sys_get_temp_dir(), 'fcm');
        file_put_contents($this->keyFile, json_encode(['project_id' => 'dabroker-test']));
        config(['services.firebase.credentials' => $this->keyFile, 'services.firebase.project_id' => null]);
        Cache::put('firebase:access-token:'.hash('sha256', $this->keyFile), 'test-access-token', 600);
    }

    protected function tearDown(): void
    {
        @unlink($this->keyFile);
        parent::tearDown();
    }

    private function notify(User $user, string $type = 'listing.submitted'): void
    {
        AccountNotification::send($user, new AccountNotification(
            $type, 'Property awaiting approval', 'Amina listed "Garden flat" for review.',
            AccountNotification::target('property_review', 'prop-1'),
        ));
    }

    public function test_a_stored_notification_is_pushed_with_its_target(): void
    {
        Http::fake([self::FCM => Http::response(['name' => 'projects/dabroker-test/messages/1'])]);
        $admin = User::factory()->create(['device_token' => 'phone-token']);

        $this->notify($admin);

        Http::assertSent(function (Request $request): bool {
            $message = $request['message'];

            return $request->hasHeader('Authorization', 'Bearer test-access-token')
                && $message['token'] === 'phone-token'
                && $message['notification'] === ['title' => 'Property awaiting approval', 'body' => 'Amina listed "Garden flat" for review.']
                && $message['data'] === ['type' => 'listing.submitted', 'kind' => 'property_review', 'id' => 'prop-1'];
        });
        $this->assertSame(1, $admin->notifications()->count(), 'the inbox entry is still stored');
    }

    public function test_nothing_is_pushed_without_a_device_or_without_firebase(): void
    {
        Queue::fake();
        $this->notify(User::factory()->create(['device_token' => null]));
        Queue::assertNothingPushed();

        config(['services.firebase.credentials' => null]);
        $this->notify(User::factory()->create(['device_token' => 'phone-token']));
        Queue::assertNothingPushed();
    }

    public function test_an_account_loaded_without_its_device_column_is_still_pushed(): void
    {
        Queue::fake();
        $stored = User::factory()->create(['device_token' => 'phone-token']);
        // Strict mode refuses to read a column the model was loaded without.
        $partial = User::query()->select(['id', 'name', 'email'])->findOrFail($stored->id);

        $this->notify($partial);

        Queue::assertPushed(SendPushNotification::class, 1);
    }

    public function test_muted_enquiry_pushes_are_not_sent_but_other_kinds_are(): void
    {
        Queue::fake();
        $user = User::factory()->create([
            'device_token' => 'phone-token',
            'notification_preferences' => ['inquiries' => ['push' => false]],
        ]);

        $this->notify($user, 'inquiry.reply');
        Queue::assertNothingPushed();

        $this->notify($user, 'booking.status');
        Queue::assertPushed(SendPushNotification::class, 1);
    }

    public function test_an_uninstalled_app_token_is_forgotten(): void
    {
        Http::fake([self::FCM => Http::response(['error' => [
            'code' => 404, 'status' => 'NOT_FOUND',
            'details' => [['@type' => 'type.googleapis.com/google.firebase.fcm.v1.FcmError', 'errorCode' => 'UNREGISTERED']],
        ]], 404)]);
        $user = User::factory()->create(['device_token' => 'stale-token']);

        $this->notify($user);

        $this->assertNull($user->fresh()->device_token);
    }

    public function test_a_firebase_outage_retries_on_a_queue_but_never_breaks_the_request(): void
    {
        Http::fake([self::FCM => Http::response(['error' => ['code' => 503]], 503)]);

        $this->expectException(RuntimeException::class);
        try {
            $user = User::factory()->create(['device_token' => 'phone-token']);
            // Inline (sync) delivery swallows the failure.
            $this->notify($user);
            $this->assertSame(1, $user->notifications()->count());
            $this->assertSame('phone-token', $user->fresh()->device_token);
        } finally {
            // The sender itself reports it as temporary, so a real queue retries.
            app(FirebasePushSender::class)->send('phone-token', 'Title', 'Body', []);
        }
    }

    public function test_the_job_sends_to_the_token_current_at_send_time(): void
    {
        Http::fake([self::FCM => Http::response(['name' => 'm'])]);
        $user = User::factory()->create(['device_token' => 'old-token']);
        $job = new SendPushNotification($user->id, 'Title', 'Body', ['type' => 'general']);

        $user->forceFill(['device_token' => null])->save();
        $job->handle(app(FirebasePushSender::class));
        Http::assertNothingSent();

        $user->forceFill(['device_token' => 'new-token'])->save();
        $job->handle(app(FirebasePushSender::class));
        Http::assertSent(fn (Request $request): bool => $request['message']['token'] === 'new-token');
    }

    public function test_a_phone_belongs_to_the_account_signed_in_on_it(): void
    {
        $first = User::factory()->create(['device_token' => 'shared-phone']);
        $second = User::factory()->create();

        $this->actingAs($second, 'sanctum')
            ->postJson('/api/v1/notifications/device-token', ['device_token' => 'shared-phone'])
            ->assertOk();

        $this->assertNull($first->fresh()->device_token);
        $this->assertSame('shared-phone', $second->fresh()->device_token);
    }

    public function test_signing_out_stops_pushes_to_that_phone(): void
    {
        $user = User::factory()->create(['device_token' => 'phone-token']);
        $token = $user->createToken('phone')->plainTextToken;

        $this->withToken($token)->postJson('/api/v1/auth/logout')->assertOk();

        $this->assertNull($user->fresh()->device_token);
    }

    public function test_sender_results_follow_firebase_errors(): void
    {
        Http::fakeSequence(self::FCM)
            ->push(['name' => 'm'])
            ->push(['error' => ['code' => 403, 'details' => [['@type' => 'type.googleapis.com/google.firebase.fcm.v1.FcmError', 'errorCode' => 'SENDER_ID_MISMATCH']]]], 403)
            ->push(['error' => ['code' => 400, 'status' => 'INVALID_ARGUMENT']], 400);
        $sender = app(FirebasePushSender::class);

        $this->assertSame(PushResult::Sent, $sender->send('t', 'Title', 'Body', []));
        $this->assertSame(PushResult::InvalidToken, $sender->send('t', 'Title', 'Body', []));
        $this->assertSame(PushResult::Rejected, $sender->send('t', 'Title', 'Body', []));
    }
}
