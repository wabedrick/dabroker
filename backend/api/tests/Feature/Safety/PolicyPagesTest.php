<?php

namespace Tests\Feature\Safety;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

class PolicyPagesTest extends TestCase
{
    use RefreshDatabase;

    #[DataProvider('pages')]
    public function test_pages_open_without_an_account_and_work_on_phones(string $path, string $text): void
    {
        $this->get($path)->assertOk()->assertSee($text)->assertSee('help@example.test')
            ->assertSee('name="viewport"', false)->assertDontSee('owner to confirm')->assertDontSee('Draft.');
    }

    public static function pages(): array
    {
        return [
            'privacy' => ['/privacy-policy', 'Companies that receive data'],
            'terms' => ['/terms-and-conditions', 'What you post'],
            'guidelines' => ['/community-guidelines', 'Report and block'],
            'refunds' => ['/refund-policy', 'When the host cancels'],
            'support' => ['/support', 'Something wrong when you arrive'],
        ];
    }

    public function test_the_short_addresses_still_lead_to_the_pages(): void
    {
        $this->get('/privacy')->assertRedirect('/privacy-policy');
        $this->get('/terms')->assertRedirect('/terms-and-conditions');
    }

    public function test_the_privacy_policy_names_the_operator_and_only_the_services_in_use(): void
    {
        config(['services.openai.api_key' => null, 'flutterwave.secret_key' => null]);
        $this->get('/privacy-policy')->assertSee('Wabwiire Edrick')->assertSee('an independent developer')->assertSee('not a registered company')
            ->assertSee('Example Hosting')->assertDontSee('OpenAI')->assertDontSee('Flutterwave')->assertSee('5 years')->assertSee('365 days');
        config(['services.openai.api_key' => 'set']);
        $this->get('/privacy-policy')->assertSee('OpenAI');
        config(['policies.legal_address' => '1 Example Road, Kampala']);
        $this->get('/privacy-policy')->assertSee('1 Example Road, Kampala');
    }

    public function test_the_pages_say_who_runs_dabroker_and_claim_no_company(): void
    {
        $this->get('/terms-and-conditions')->assertSee('Wabwiire Edrick')->assertSee('not a registered company');
        foreach (['/privacy-policy', '/terms-and-conditions', '/community-guidelines', '/refund-policy', '/support', '/delete-account'] as $path) {
            $this->assertDoesNotMatchRegularExpression('/\b(Ltd|Limited|LLC|Inc|incorporated)\b/i', strip_tags($this->get($path)->getContent()), $path);
        }
    }

    public function test_the_privacy_policy_separates_the_phones_area_from_a_propertys_pin(): void
    {
        $this->get('/privacy-policy')->assertSee('Approximate location')->assertSee('Exact position of a property')
            ->assertSee('not from your phone');
    }

    public function test_the_pages_describe_online_payment_only_while_it_is_on(): void
    {
        config(['flutterwave.secret_key' => null]);
        $this->get('/terms-and-conditions')->assertSee('does not take payments at the moment')->assertDontSee('Flutterwave');
        $this->get('/refund-policy')->assertSee('Online payment is switched off');
        config(['flutterwave.secret_key' => 'FLWSECK-live', 'flutterwave.live_enabled' => true, 'flutterwave.webhook_hash' => 'x']);
        $this->get('/terms-and-conditions')->assertSee('Flutterwave')->assertDontSee('does not take payments at the moment');
        $this->get('/privacy-policy')->assertSee('Flutterwave');
        $this->get('/refund-policy')->assertDontSee('Online payment is switched off');
    }

    public function test_links_to_the_pages_use_the_website_when_it_is_set(): void
    {
        $this->getJson('/api/v1/policies')->assertJsonPath('data.links.privacy', url('/privacy-policy'));
        config(['app.public_pages_url' => 'https://www.example.test/']);
        $this->getJson('/api/v1/policies')->assertJsonPath('data.links.privacy', 'https://www.example.test/privacy-policy')
            ->assertJsonPath('data.links.delete_account', 'https://www.example.test/delete-account');
    }

    public function test_the_refund_policy_follows_the_booking_rules(): void
    {
        $this->get('/refund-policy')->assertSee('5 days or more before check-in')->assertSee('Between 1 day and 5 days')->assertSee('50%');
        config(['bookings.terms.full_refund_hours' => 60, 'bookings.terms.partial_refund_percent' => 30]);
        $this->get('/refund-policy')->assertSee('60 hours or more before check-in')->assertSee('30%');
    }

    #[DataProvider('unapproved')]
    public function test_unapproved_policies_are_not_published_or_agreed_to(array $settings): void
    {
        config(['policies.enforce' => true, ...$settings]);
        foreach (['/privacy-policy', '/terms-and-conditions', '/community-guidelines', '/refund-policy'] as $path) {
            $this->get($path)->assertStatus(503)->assertHeader('X-Robots-Tag', 'noindex')->assertDontSee('What we collect');
        }
        $this->get('/support')->assertOk();
        $this->get('/delete-account')->assertOk();

        $account = ['name' => 'New Person', 'email' => 'new@example.test', 'password' => 'long-password', 'password_confirmation' => 'long-password'];
        $this->postJson('/api/v1/auth/register', [...$account, 'accepted_policy_version' => config('policies.version')])->assertCreated();
        $this->actingAs(User::factory()->create(), 'sanctum');
        $this->postJson('/api/v1/policies/accept', ['version' => config('policies.version')])->assertConflict();
        $this->assertDatabaseCount('policy_acceptances', 0);
        // Posting reaches the ordinary checks instead of asking for agreement.
        $this->postJson('/api/v1/ratings', [])->assertUnprocessable();
    }

    public static function unapproved(): array
    {
        return [
            'never approved' => [['policies.approved_version' => null]],
            'an older version was approved' => [['policies.approved_version' => '2026-01-01']],
            'service companies unknown' => [['policies.service_providers' => null]],
            'support email unknown' => [['policies.support_email' => '']],
        ];
    }
}
