<?php

namespace Tests\Feature\Account;

use App\Mail\OtpMail;
use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Mail;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class DeleteAccountPageTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        Mail::fake();
        config(['policies.support_email' => 'help@example.test']);
    }

    #[DataProvider('publicPages')]
    public function test_public_pages_open_without_an_account(string $path, string $text): void
    {
        $this->get($path)->assertOk()->assertSee('DaBroker')->assertSee($text)->assertSee('help@example.test');
    }

    public static function publicPages(): array
    {
        return [
            'deletion' => ['/delete-account', 'What we keep, and for how long'],
            'terms' => ['/terms', 'What you post'],
            'privacy' => ['/privacy', 'Who receives it'],
            'guidelines' => ['/community-guidelines', 'Report and block'],
        ];
    }

    public function test_an_emailed_code_deletes_the_account(): void
    {
        $user = User::factory()->create(['email' => 'asha@example.test']);
        $code = $this->requestCode('asha@example.test');
        $this->get('/delete-account')->assertSee('Code from the email');

        $this->post('/delete-account/confirm', ['code' => $code])->assertSessionHasErrors('understood');
        $this->assertNotNull($user->fresh());
        $this->post('/delete-account/confirm', ['code' => $code, 'understood' => '1'])->assertOk()->assertSee('Your account was deleted');
        $this->assertDatabaseHas('users', ['id' => $user->id, 'email' => null, 'status' => 'deleted']);
        $this->assertDatabaseHas('account_deletions', ['user_id' => $user->id, 'channel' => 'website']);
    }

    public function test_the_answers_never_show_whether_an_account_exists(): void
    {
        User::factory()->create(['email' => 'asha@example.test']);
        $pages = [];
        foreach (['asha@example.test', 'nobody@example.test'] as $email) {
            $this->flushSession();
            $asked = $this->post('/delete-account/code', ['email' => $email]);
            $asked->assertRedirect('/delete-account#request');
            $form = $this->get('/delete-account')->assertOk()->getContent();
            $this->post('/delete-account/confirm', ['code' => '000000', 'understood' => '1'])->assertRedirect('/delete-account#request');
            $refused = $this->get('/delete-account')->assertSee('This code is wrong or has expired')->getContent();
            $pages[] = preg_replace('/name="_token" value="[^"]+"/', '', str_replace($email, 'EMAIL', $form.$refused));
        }
        $this->assertSame($pages[0], $pages[1]);
        Mail::assertSent(OtpMail::class, 1);
    }

    public function test_one_address_cannot_be_used_to_flood_a_person_or_to_tell_accounts_apart(): void
    {
        User::factory()->create(['email' => 'asha@example.test']);
        config(['otp.max_sends_per_hour' => 2]);
        foreach (range(1, 4) as $ignored) {
            $this->post('/delete-account/code', ['email' => 'asha@example.test'])->assertRedirect('/delete-account#request');
        }
        Mail::assertSent(OtpMail::class, 2);
    }

    public function test_a_code_for_something_else_or_another_person_does_not_work(): void
    {
        $user = User::factory()->create(['email' => 'asha@example.test']);
        User::factory()->create(['email' => 'ben@example.test']);
        $code = $this->requestCode('asha@example.test');
        $this->flushSession();
        $this->requestCode('ben@example.test');
        $this->post('/delete-account/confirm', ['code' => $code, 'understood' => '1'])->assertSessionHasErrors('code');
        $this->postJson('/api/v1/auth/email/verify', ['identifier' => 'asha@example.test', 'purpose' => 'account_deletion', 'otp' => $code])->assertUnprocessable();
        $this->postJson('/api/v1/auth/email/resend', ['identifier' => 'asha@example.test', 'purpose' => 'account_deletion'])->assertUnprocessable();
        $this->assertDatabaseCount('account_deletions', 0);
        $this->assertNotNull($user->fresh()->email);
    }

    public function test_a_suspended_person_can_still_have_their_data_erased(): void
    {
        $user = User::factory()->create(['email' => 'asha@example.test', 'status' => 'banned']);
        $code = $this->requestCode('asha@example.test');
        $this->post('/delete-account/confirm', ['code' => $code, 'understood' => '1'])->assertOk();
        $this->assertDatabaseHas('users', ['id' => $user->id, 'email' => null]);
    }

    private function requestCode(string $email): string
    {
        $this->post('/delete-account/code', ['email' => $email])->assertRedirect();

        return Mail::sent(OtpMail::class)->last()->code;
    }
}
