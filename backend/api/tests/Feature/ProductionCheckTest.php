<?php

namespace Tests\Feature;

use App\Services\ProductionReadiness;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;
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
            'cors.allowed_origins' => [], 'logging.default' => 'stack', 'logging.channels.stack.channels' => ['daily'],
        ]);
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
