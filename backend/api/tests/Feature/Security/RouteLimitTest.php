<?php

namespace Tests\Feature\Security;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Mail;
use Illuminate\Support\Facades\Route;
use Illuminate\Testing\TestResponse;
use Tests\TestCase;

class RouteLimitTest extends TestCase
{
    use RefreshDatabase;

    public function test_failed_sign_ins_do_not_use_up_the_password_reset(): void
    {
        Mail::fake();
        $user = User::factory()->create();
        for ($attempt = 0; $attempt < 5; $attempt++) {
            $this->signIn($user)->assertUnprocessable();
        }
        $this->signIn($user)->assertTooManyRequests();

        for ($attempt = 0; $attempt < 3; $attempt++) {
            $this->postJson('/api/v1/auth/password/forgot', ['identifier' => $user->email])->assertOk();
        }
        $this->postJson('/api/v1/auth/password/forgot', ['identifier' => $user->email])->assertTooManyRequests();
    }

    public function test_addresses_of_one_route_share_its_limit_and_people_do_not(): void
    {
        Route::middleware(['api', 'throttle:2,1'])->get('/limit-test/{item}', fn () => 'ok');
        Route::middleware(['api', 'throttle:2,1'])->get('/other-limit-test', fn () => 'ok');

        $this->actingAs(User::factory()->create());
        $this->getJson('/limit-test/1')->assertOk();
        $this->getJson('/limit-test/2')->assertOk();
        $this->getJson('/limit-test/3')->assertTooManyRequests();
        $this->getJson('/other-limit-test')->assertOk();

        $this->actingAs(User::factory()->create());
        $this->getJson('/limit-test/3')->assertOk();
    }

    private function signIn(User $user): TestResponse
    {
        return $this->postJson('/api/v1/auth/login', ['identifier' => $user->email, 'password' => 'not-the-password']);
    }
}
