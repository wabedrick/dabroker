<?php

namespace Tests\Feature\Security;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Route;
use RuntimeException;
use Spatie\Permission\Models\Role;
use Tests\TestCase;

class ErrorMonitorTest extends TestCase
{
    use RefreshDatabase;

    private User $super;

    protected function setUp(): void
    {
        parent::setUp();
        config(['security.server_error_alerts' => true]);
        $this->super = User::factory()->create(['status' => 'active']);
        $this->super->assignRole(Role::findOrCreate('super_admin', 'web'));
        Route::get('/broken', fn () => throw new RuntimeException('secret typed by asha@example.test'));
        Route::get('/refused', fn () => abort(404));
    }

    private function alerts()
    {
        return $this->super->notifications()->get()->where('data.title', 'Server error');
    }

    public function test_super_admins_hear_about_a_fault_once_an_hour_without_its_message(): void
    {
        $this->get('/broken')->assertStatus(500);
        $this->get('/broken')->assertStatus(500);
        $this->assertCount(1, $this->alerts());
        $body = $this->alerts()->first()->data['body'];
        $this->assertStringContainsString('RuntimeException at ErrorMonitorTest.php:', $body);
        $this->assertStringNotContainsString('asha', $body);
        $this->travel(61)->minutes();
        $this->get('/broken');
        $this->assertCount(2, $this->alerts());
    }

    public function test_an_outage_sends_a_few_alerts_only(): void
    {
        $throw = fn (int $line) => eval(str_repeat("\n", $line).'throw new \RuntimeException("x");');
        foreach (range(1, 9) as $line) {
            try {
                $throw($line);
            } catch (RuntimeException $error) {
                report($error);
            }
        }
        $this->assertCount(5, $this->alerts());
    }

    public function test_ordinary_refusals_are_not_faults_and_a_broken_cache_does_no_harm(): void
    {
        $this->get('/refused')->assertNotFound();
        $this->assertCount(0, $this->alerts());
        Cache::shouldReceive('add')->andThrow(new RuntimeException('cache down'));
        $this->get('/broken')->assertStatus(500);
        $this->assertCount(0, $this->alerts());
    }
}
