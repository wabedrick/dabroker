<?php

namespace Tests\Feature;

use App\Models\User;
use App\Services\ProductionReadiness;
use Database\Seeders\DemoAdminSeeder;
use Database\Seeders\DemoPropertySeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;
use RuntimeException;
use Spatie\Permission\Models\Role;
use Tests\TestCase;

class ProductionCheckTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        Storage::fake('public');
        Storage::fake('private');
        Http::fake(['https://api.example.test/up' => Http::response('ok')]);
        Cache::put('scheduler:last_success', now()->toIso8601String());
        $this->app->detectEnvironment(fn (): string => 'production');
        config([
            'app.debug' => false, 'app.url' => 'https://api.example.test', 'cache.default' => 'database', 'queue.default' => 'database',
            'photos.disk' => 'public', 'marketplace.evidence_disk' => 'private', 'session.secure' => true, 'session.http_only' => true,
            'mail.default' => 'smtp', 'mail.mailers.smtp.host' => 'smtp.provider.test', 'mail.from.address' => 'hello@dabroker.test',
            'app.frontend_url' => 'https://example.test', 'cors.allowed_origins' => ['https://example.test'],
            'sanctum.stateful' => ['example.test'], 'session.domain' => '.example.test',
            'marketplace.digital_purchases_enabled' => false, 'flutterwave.secret_key' => null, 'security.backup_marker' => sys_get_temp_dir().'/dabroker-backup-marker',
            'logging.default' => 'stack', 'logging.channels.stack.channels' => ['daily'],
        ]);
        touch(sys_get_temp_dir().'/dabroker-backup-marker');
        Cache::store('database')->put('scheduler:last_success', now()->toIso8601String());
    }

    public function test_a_server_that_is_set_up_passes_and_keeps_no_test_files(): void
    {
        $this->assertNotContains(ProductionReadiness::FAIL, $this->results(), json_encode(resolve(ProductionReadiness::class)->results()));
        $this->artisan('production:check')->assertSuccessful();
        $this->assertSame([], Storage::disk('public')->allFiles());
        $this->assertSame([], Storage::disk('private')->allFiles());
    }

    public function test_dangerous_settings_fail(): void
    {
        $settings = [
            'Debug mode' => ['app.debug' => true],
            'Web address' => ['app.url' => 'http://api.example.test'],
            'Background jobs' => ['queue.default' => 'sync'],
            'Email' => ['mail.default' => 'log'],
            'Sessions' => ['session.secure' => false],
            'Allowed websites' => ['cors.allowed_origins' => ['*']],
            'Photo storage' => ['photos.disk' => 'missing-disk'],
            'Policy pages' => ['policies.approved_version' => null],
            'Test payments' => ['marketplace.sandbox_billing' => true],
            'Online payments' => ['flutterwave.secret_key' => 'FLWSECK_TEST-abc'],
            'Plans and promotions' => ['marketplace.digital_purchases_enabled' => true],
            'Backups' => ['security.backup_marker' => 'missing-file'],
        ];
        foreach ($settings as $name => $change) {
            $before = array_combine(array_keys($change), array_map(config(...), array_keys($change)));
            config($change);
            $this->assertSame(ProductionReadiness::FAIL, $this->results()[$name], $name);
            config($before);
        }
        config(['app.debug' => true]);
        $this->artisan('production:check')->assertFailed();
    }

    public function test_demo_accounts_cannot_be_made_in_production_and_are_noticed(): void
    {
        $this->artisan('db:seed', ['--force' => true])->assertSuccessful();
        $this->assertSame(0, User::count());
        $this->assertSame(ProductionReadiness::OK, $this->results()['Demo accounts']);
        foreach ([DemoAdminSeeder::class, DemoPropertySeeder::class] as $seeder) {
            try {
                (new $seeder)->run();
                $this->fail($seeder.' ran in production');
            } catch (RuntimeException) {
                $this->assertSame(0, User::count());
            }
        }

        // The documented way to make the first administrator.
        $person = User::factory()->create(['email' => 'admin@example.com']);
        $person->assignRole(Role::where('name', 'super_admin')->get());
        $this->assertTrue($person->fresh()->hasRole('super_admin'));
        $this->assertSame(ProductionReadiness::FAIL, $this->results()['Demo accounts']);
    }

    public function test_a_separate_website_needs_every_address_setting_to_agree(): void
    {
        $name = 'Website and API addresses';
        foreach ([['app.frontend_url' => null], ['app.frontend_url' => 'http://example.test'], ['cors.allowed_origins' => ['https://other.test']],
            ['sanctum.stateful' => ['other.test']], ['session.domain' => null], ['session.domain' => 'api.example.test'], ['session.domain' => 'ample.test']] as $change) {
            $before = array_map(config(...), array_combine(array_keys($change), array_keys($change)));
            config($change);
            $this->assertSame(ProductionReadiness::FAIL, $this->results()[$name], json_encode($change));
            config($before);
        }
        config(['app.frontend_url' => 'https://api.example.test', 'cors.allowed_origins' => [], 'session.domain' => null]);
        $this->assertSame(ProductionReadiness::OK, $this->results()[$name]);
    }

    public function test_live_payments_are_pointed_out(): void
    {
        config(['flutterwave.live_enabled' => true]);
        $this->assertSame(ProductionReadiness::WARN, $this->results()['Online payments']);
    }

    public function test_stopped_background_work_and_missing_migrations_fail(): void
    {
        Cache::store('database')->forget('scheduler:last_success');
        DB::table('jobs')->insert(['queue' => 'default', 'payload' => '{}', 'attempts' => 0,
            'available_at' => now()->subHour()->timestamp, 'created_at' => now()->subHour()->timestamp]);
        DB::table('migrations')->orderByDesc('id')->limit(1)->delete();
        $results = $this->results();
        foreach (['Scheduled tasks', 'Background jobs', 'Database changes'] as $name) {
            $this->assertSame(ProductionReadiness::FAIL, $results[$name], $name);
        }
    }

    public function test_it_never_prints_the_values_of_secrets(): void
    {
        config(['app.key' => 'base64:very-secret', 'services.openai.api_key' => 'sk-very-secret', 'logging.channels.slack.url' => 'https://hooks.test/very-secret',
            'mail.mailers.smtp.password' => 'very-secret', 'photos.disk' => 'very-secret']);
        $this->artisan('production:check')->doesntExpectOutputToContain('very-secret');
    }

    /** @return array<string, string> */
    private function results(): array
    {
        return array_column(resolve(ProductionReadiness::class)->results(), 'result', 'name');
    }
}
