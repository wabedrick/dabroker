<?php

namespace Tests\Feature\Security;

use App\Models\User;
use App\Services\SecurityMonitor;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Log;
use Monolog\Handler\TestHandler;
use Monolog\LogRecord;
use Tests\TestCase;

/**
 * Security events reach the security log without secrets, spikes alert super
 * admins once, admin grants always alert, and the daily summary counts them.
 */
class SecurityMonitoringTest extends TestCase
{
    use RefreshDatabase;

    private TestHandler $log;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(BasePermissionsSeeder::class);
        $this->log = new TestHandler;
        config(['logging.channels.security' => ['driver' => 'monolog', 'handler' => TestHandler::class]]);
        Log::forgetChannel('security');
        Log::channel('security')->getLogger()->setHandlers([$this->log]);
    }

    /** @return list<LogRecord> */
    private function events(string $event): array
    {
        return array_values(array_filter($this->log->getRecords(), fn (LogRecord $record) => $record->message === $event));
    }

    private function securityAlerts(User $user): array
    {
        return $user->notifications()->get()->filter(fn ($n) => ($n->data['type'] ?? null) === 'security.alert')
            ->map(fn ($n) => $n->data)->values()->all();
    }

    public function test_failed_sign_ins_are_logged_without_what_was_typed_and_a_lock_is_recorded(): void
    {
        $account = User::factory()->create(['email' => 'target@example.com']);

        for ($attempt = 0; $attempt < 10; $attempt++) {
            $this->withServerVariables(['REMOTE_ADDR' => '203.0.113.'.($attempt + 1)])
                ->postJson('/api/v1/auth/login', ['identifier' => 'target@example.com', 'password' => 'Guess-'.$attempt, 'device_name' => 'test'])
                ->assertStatus(422);
        }

        $failures = $this->events('auth.login_failed');
        $this->assertCount(10, $failures);
        $this->assertSame($account->id, $failures[0]->context['account_id']);
        $this->assertSame('203.0.113.1', $failures[0]->context['ip']);
        $this->assertSame('/api/v1/auth/login', $failures[0]->context['path']);
        // Every attempt on one account shares a fingerprint, so a spread-out attack is visible.
        $this->assertCount(1, array_unique(array_map(fn ($r) => $r->context['identifier_fingerprint'], $failures)));

        $locks = $this->events('auth.account_locked');
        $this->assertCount(1, $locks);
        $this->assertSame(10, $locks[0]->context['failures']);

        $written = json_encode(array_map(fn (LogRecord $r) => $r->toArray(), $this->log->getRecords()));
        $this->assertStringNotContainsString('target@example.com', $written);
        $this->assertStringNotContainsString('Guess-', $written);
    }

    public function test_a_spike_alerts_super_admins_once_per_cooldown(): void
    {
        config(['security.alert_thresholds' => ['rate_limit.exceeded' => 3] + config('security.alert_thresholds')]);
        $super = User::factory()->create()->assignRole('super_admin');
        $admin = User::factory()->create()->assignRole('admin');
        $monitor = resolve(SecurityMonitor::class);

        $monitor->record('rate_limit.exceeded');
        $monitor->record('rate_limit.exceeded');
        $this->assertSame([], $this->securityAlerts($super));

        $monitor->record('rate_limit.exceeded');
        $monitor->record('rate_limit.exceeded');
        $alerts = $this->securityAlerts($super);
        $this->assertCount(1, $alerts);
        $this->assertStringContainsString('requests refused for going over a rate limit', $alerts[0]['body']);
        $this->assertSame([], $this->securityAlerts($admin), 'Only super admins get security alerts.');
    }

    public function test_refused_requests_are_logged(): void
    {
        config(['marketplace.browse_per_minute_guest' => 1]);
        $this->getJson('/api/v1/properties')->assertOk();
        $this->getJson('/api/v1/properties')->assertStatus(429);
        $this->assertCount(1, $this->events('rate_limit.exceeded'));

        $this->actingAs(User::factory()->create(), 'sanctum')
            ->getJson('/api/v1/admin/dashboard/stats')->assertForbidden();
        $denied = $this->events('access.denied');
        $this->assertCount(1, $denied);
        $this->assertSame('/api/v1/admin/dashboard/stats', $denied[0]->context['path']);
    }

    public function test_badly_signed_payment_webhooks_are_logged(): void
    {
        config(['marketplace.sandbox_billing' => true, 'marzpay.sandbox_enabled' => true,
            'marzpay.sandbox_account_confirmed' => true, 'marzpay.api_key' => 'test-key',
            'marzpay.api_secret' => 'test-secret', 'marzpay.webhook_secret' => 'test-signing-secret',
            'marzpay.callback_url' => 'https://sandbox.example.test/callback']);

        $this->postJson('/api/v1/marketplace/webhooks/marzpay-sandbox', [], [
            'X-MarzPay-Timestamp' => (string) now()->timestamp, 'X-MarzPay-Signature' => 'v1='.str_repeat('a', 64),
        ])->assertUnauthorized();
        $this->postJson('/api/v1/marketplace/webhooks/marzpay-sandbox')->assertUnauthorized();

        $events = $this->events('webhook.signature_rejected');
        $this->assertCount(2, $events);
        $this->assertSame(['marzpay', 'signature_mismatch'], [$events[0]->context['provider'], $events[0]->context['reason']]);
        $this->assertSame('missing_stale_or_malformed', $events[1]->context['reason']);
    }

    public function test_granting_an_admin_role_always_alerts_every_super_admin(): void
    {
        $super = User::factory()->create(['name' => 'Owner'])->assignRole('super_admin');
        $other = User::factory()->create()->assignRole('super_admin');
        $first = User::factory()->create(['name' => 'New Staff']);
        $second = User::factory()->create();

        $this->actingAs($super, 'sanctum')->postJson('/api/v1/admin/users/'.$first->id.'/promote')->assertOk();
        $this->postJson('/api/v1/admin/users/'.$second->id.'/promote')->assertOk();

        $this->assertCount(2, $this->events('admin.privilege_granted'));
        $this->assertSame(['admin'], $this->events('admin.privilege_granted')[0]->context['roles']);
        foreach ([$super, $other] as $recipient) {
            $alerts = $this->securityAlerts($recipient);
            $this->assertCount(2, $alerts);
            $this->assertStringContainsString('Owner gave New Staff', $alerts[0]['body']);
        }
    }

    public function test_status_and_role_removals_by_admins_are_logged_without_alerting(): void
    {
        $super = User::factory()->create()->assignRole('super_admin');
        $admin = User::factory()->create()->assignRole('admin', 'buyer');

        $this->actingAs($super, 'sanctum')->patchJson('/api/v1/admin/users/'.$admin->id, ['roles' => ['buyer']])->assertOk();
        $this->postJson('/api/v1/admin/users/'.$admin->id.'/ban')->assertOk();

        $this->assertSame(['admin'], $this->events('admin.privilege_removed')[0]->context['roles']);
        $this->assertSame('active', $this->events('admin.account_status_changed')[0]->context['from']);
        $this->assertSame([], $this->securityAlerts($super));
    }

    public function test_the_daily_summary_counts_the_last_day_and_stays_quiet_otherwise(): void
    {
        $super = User::factory()->create()->assignRole('super_admin');

        $this->artisan('security:digest')->expectsOutput('No security events in the last 24 hours.')->assertSuccessful();
        $this->assertSame([], $this->securityAlerts($super));

        $monitor = resolve(SecurityMonitor::class);
        $monitor->record('auth.login_failed');
        $monitor->record('auth.login_failed');
        $monitor->record('webhook.signature_rejected');
        $this->travel(1)->hours();

        $this->artisan('security:digest')->assertSuccessful();
        $alerts = $this->securityAlerts($super);
        $this->assertCount(1, $alerts);
        $this->assertSame('Security summary for the last 24 hours', $alerts[0]['title']);
        $this->assertStringContainsString('2 failed sign-ins', $alerts[0]['body']);
        $this->assertStringContainsString('1 payment webhooks refused for a bad signature', $alerts[0]['body']);

        $this->travel(25)->hours();
        $this->assertSame([], $monitor->countsForLastDay());
    }
}
