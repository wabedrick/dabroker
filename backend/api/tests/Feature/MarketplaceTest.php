<?php

namespace Tests\Feature;

use App\Contracts\MarketplacePaymentGateway;
use App\Contracts\VerifiedMarketplacePayment;
use App\Models\Booking;
use App\Models\MarketplaceEvidence;
use App\Models\MarketplaceOffer;
use App\Models\MarketplaceVerification;
use App\Models\Lodging;
use App\Models\Property;
use App\Models\User;
use App\Mail\OtpMail;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Mail;
use App\Services\BookingQuoteService;
use App\Services\MarketplacePaymentService;
use Database\Seeders\BasePermissionsSeeder;
use Database\Seeders\UgandaMarketplaceSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Symfony\Component\HttpKernel\Exception\HttpException;
use Tests\TestCase;

class MarketplaceTest extends TestCase
{
    use RefreshDatabase;

    public function test_evidence_policy_changes_require_fresh_consent_and_record_the_accepted_version(): void
    {
        Storage::fake('private');
        config(['marketplace.consent_version' => 'v2', 'marketplace.retention_days' => 90]);
        $this->actingAs(User::factory()->create()->fresh());
        $this->getJson('/api/v1/marketplace/verifications')->assertOk()
            ->assertJsonPath('evidence_policy.version', 'v2')
            ->assertJsonPath('evidence_policy.retention_days', 90);
        $payload = ['kind' => 'identity', 'consent' => true,
            'documents' => [UploadedFile::fake()->createWithContent('identity.pdf', "%PDF-1.4\nexample")]];
        $this->postJson('/api/v1/marketplace/verifications', $payload)
            ->assertUnprocessable()->assertJsonValidationErrors('consent_version');
        $this->postJson('/api/v1/marketplace/verifications', [...$payload, 'consent_version' => 'v1'])
            ->assertUnprocessable()->assertJsonValidationErrors('consent_version');
        $this->assertDatabaseCount('marketplace_verifications', 0);
        $this->postJson('/api/v1/marketplace/verifications', [...$payload, 'consent_version' => 'v2'])
            ->assertCreated();
        $this->assertDatabaseHas('marketplace_verifications', ['consent_version' => 'v2']);
    }

    public function test_retention_continues_after_storage_failure_and_retries_the_retained_document(): void
    {
        config(['marketplace.retention_days' => 1]);
        $owner = User::factory()->create();
        $case = MarketplaceVerification::create(['kind' => 'identity', 'submitted_by' => $owner->id, 'status' => 'rejected']);
        $case->forceFill(['created_at' => now()->subDays(2)])->save();
        $first = $case->evidence()->create(['disk' => 'private', 'path' => 'first.encrypted', 'content_type' => 'application/pdf']);
        $second = $case->evidence()->create(['disk' => 'private', 'path' => 'second.encrypted', 'content_type' => 'application/pdf']);
        $disk = \Mockery::mock(\Illuminate\Contracts\Filesystem\Filesystem::class);
        Storage::shouldReceive('disk')->with('private')->andReturn($disk);
        $disk->shouldReceive('delete')->with($first->path)->once()->andThrow(new \RuntimeException('Storage unavailable'));
        $disk->shouldReceive('delete')->with($second->path)->once()->andReturn(true);
        $this->artisan('marketplace:maintain-evidence')->assertFailed();
        $this->assertDatabaseHas('marketplace_evidence', ['id' => $first->id]);
        $this->assertDatabaseMissing('marketplace_evidence', ['id' => $second->id]);
        $disk->shouldReceive('delete')->with($first->path)->once()->andReturn(true);
        $this->artisan('marketplace:maintain-evidence')->assertSuccessful();
        $this->assertDatabaseCount('marketplace_evidence', 0);
        $this->assertDatabaseHas('marketplace_verifications', ['id' => $case->id]);
    }

    public function test_transition_preserves_listings_and_requires_review_even_with_general_enforcement_disabled(): void
    {
        config(['marketplace.enforce_verification' => false]);
        $this->seed(BasePermissionsSeeder::class);
        $admin = User::factory()->create();
        $admin->assignRole('admin');
        $manager = User::factory()->create(['preferred_role' => 'agent', 'phone' => '+256700000123']);
        $agentRole = \Spatie\Permission\Models\Role::findOrCreate('agent', 'web');
        $manager->assignRole($agentRole);
        $existing = Property::factory()->create(['owner_id' => $manager->id, 'status' => 'approved']);
        $listing = Property::factory()->create(['owner_id' => $manager->id, 'status' => 'pending']);
        $approve = "/api/v1/admin/properties/{$listing->public_id}/approve";
        $this->actingAs($admin)->postJson($approve)->assertUnprocessable();
        $this->patchJson("/api/v1/admin/users/{$manager->id}", [
            'roles' => ['seller'],
        ])->assertOk();
        $this->assertSame('seller', $manager->fresh()->preferred_role);
        $this->assertTrue($manager->fresh()->hasAllRoles(['buyer', 'seller']));
        $this->assertTrue((bool) $manager->fresh()->legacy_listing_manager);
        $this->postJson($approve)->assertUnprocessable()->assertJsonValidationErrors('verification');
        $this->patchJson("/api/v1/admin/users/{$manager->id}", ['roles' => ['agent']])->assertUnprocessable();
        $this->assertDatabaseHas('properties', ['id' => $existing->id, 'status' => 'approved']);
        $this->assertDatabaseHas('properties', ['id' => $listing->id, 'status' => 'pending']);
        $verification = app(\App\Services\MarketplaceVerificationService::class);
        $manager->forceFill([
            'marketplace_phone_proof' => $verification->contactProof($manager->phone),
            'marketplace_email_proof' => $verification->contactProof($manager->email),
        ])->save();
        $decision = ['submitted_by' => $manager->id, 'reviewed_by' => $admin->id, 'reviewed_at' => now(), 'status' => 'approved'];
        MarketplaceVerification::create([...$decision, 'kind' => 'identity',
            'subject_fingerprint' => $verification->identityFingerprint($manager)]);
        $this->postJson($approve)->assertUnprocessable();
        MarketplaceVerification::create([...$decision, 'kind' => 'ownership', 'property_id' => $listing->id,
            'subject_fingerprint' => $verification->listingFingerprint($listing->fresh())]);
        $this->postJson($approve)->assertOk();
        $this->assertDatabaseHas('properties', ['id' => $listing->id, 'status' => 'approved', 'owner_id' => $manager->id]);
    }

    public function test_retention_blocks_access_before_cleanup_and_preserves_decisions_and_audit_history(): void
    {
        $this->freezeSecond();
        config(['marketplace.retention_days' => 7, 'marketplace.valid_days' => 30]);
        $disk = Storage::fake('private');
        $this->seed(BasePermissionsSeeder::class);
        $owner = User::factory()->create();
        $reviewer = User::factory()->create();
        $reviewer->givePermissionTo('admin.verify_users');
        $this->actingAs($owner);
        $approved = $this->submit('identity');
        $pending = $this->submit('identity');
        $document = MarketplaceEvidence::where('public_id', $approved['documents'][0])->firstOrFail();
        $review = '/api/v1/admin/marketplace/verifications/';
        $download = $review.$approved['id'].'/documents/'.$document->public_id;
        $this->actingAs($reviewer)->patchJson($review.$approved['id'], ['status' => 'approved'])->assertOk();
        $this->travelTo($document->created_at->copy()->addDays(7)->subSecond());
        $this->get($download)->assertOk()->assertSee('private evidence');
        $this->travel(1)->seconds();
        $this->getJson($download)->assertNotFound();
        $this->patchJson($review.$pending['id'], ['status' => 'approved'])->assertConflict();
        $this->getJson(rtrim($review, '/'))->assertOk()->assertJsonCount(0, 'data.0.documents');
        $disk->assertExists($document->path);
        $this->actingAs($owner);
        $renewal = $this->submit('identity');
        $this->artisan('marketplace:maintain-evidence')->assertSuccessful();
        $this->artisan('marketplace:maintain-evidence')->assertSuccessful();
        $disk->assertMissing($document->path);
        $this->assertDatabaseCount('marketplace_evidence', 1);
        $this->assertDatabaseHas('marketplace_evidence', ['public_id' => $renewal['documents'][0]]);
        $this->assertDatabaseHas('marketplace_verifications', ['public_id' => $approved['id'], 'status' => 'approved']);
        $this->assertDatabaseHas('marketplace_verifications', ['public_id' => $pending['id'], 'status' => 'expired']);
        $this->assertDatabaseHas('moderation_logs', ['action' => 'marketplace_evidence_accessed', 'performed_by' => $reviewer->id]);
    }

    public function test_publication_requires_review_and_only_reviewers_can_access_evidence(): void
    {
        config(['marketplace.enforce_verification' => true]);
        $this->seed(BasePermissionsSeeder::class);
        Storage::fake('private');
        $owner = User::factory()->create(['phone' => '+256700000001']);
        $reviewer = User::factory()->create();
        $reviewer->assignRole('admin');
        $property = Property::factory()->create(['owner_id' => $owner->id, 'status' => 'pending']);
        $approve = "/api/v1/admin/properties/{$property->public_id}/approve";
        $this->actingAs($reviewer)->postJson($approve)->assertUnprocessable();

        config(['otp.driver' => 'twilio', 'otp.channels.twilio.sid' => 'test',
            'otp.channels.twilio.token' => 'test', 'otp.channels.twilio.from' => '+15555550123']);
        Http::fake(['api.twilio.com/*' => Http::response([], 201)]);
        Http::preventStrayRequests();
        Mail::fake();
        $this->actingAs($owner);
        $contact = '/api/v1/marketplace/contact';
        $this->postJson($contact.'/send', ['channel' => 'phone'])->assertNoContent();
        $this->postJson($contact.'/send', ['channel' => 'email'])->assertNoContent();
        $sms = Http::recorded()->sole()[0];
        $this->assertSame($owner->phone, $sms['To']);
        $this->assertSame(1, preg_match('/\b(\d{6})\b/', $sms['Body'], $match));
        $this->postJson($contact.'/verify', ['channel' => 'phone', 'code' => $match[1]])->assertNoContent();
        $mail = Mail::sent(OtpMail::class)->sole();
        $this->assertTrue($mail->hasTo($owner->email));
        $this->postJson($contact.'/verify', ['channel' => 'email', 'code' => $mail->code])->assertNoContent();
        $this->actingAs($owner->fresh())->getJson('/api/v1/marketplace/verifications')
            ->assertJsonPath('contact_verified.phone', true)->assertJsonPath('contact_verified.email', true);
        $identity = $this->submit('identity');
        $ownership = $this->submit('property', $property->public_id);
        $evidence = MarketplaceEvidence::where('public_id', $ownership['documents'][0])->firstOrFail();
        $this->assertStringNotContainsString('private evidence', Storage::disk('private')->get($evidence->path));

        $review = "/api/v1/admin/marketplace/verifications/{$ownership['id']}";
        $download = $review.'/documents/'.$evidence->public_id;
        $this->getJson($download)->assertForbidden();
        $this->actingAs($reviewer)->get($download)->assertOk()->assertSee('private evidence');
        $access = \App\Models\ModerationLog::where('action', 'marketplace_evidence_accessed')->latest('id')->firstOrFail();
        $this->assertSame(['document_id' => $evidence->public_id], $access->meta);
        $this->patchJson($review, ['status' => 'approved'])->assertUnprocessable();
        $decision = ['status' => 'approved', 'location_confirmed' => true, 'inspected_on' => now()->subDays(10)->toDateString()];
        $this->patchJson($review, [...$decision, 'inspection_document' => $identity['documents'][0]])->assertUnprocessable();
        $this->patchJson($review, [...$decision, 'inspection_document' => $evidence->public_id])->assertOk();
        $this->patchJson("/api/v1/admin/marketplace/verifications/{$identity['id']}", ['status' => 'approved'])->assertOk();
        $this->postJson($approve)->assertOk();
        $this->getJson("/api/v1/properties/{$property->public_id}")->assertOk()
            ->assertJsonPath('data.identity_checks.physically_inspected', true)
            ->assertJsonMissingPath('data.inspection_document')
            ->assertJsonMissingPath('data.documents');
        config(['marketplace.valid_days' => 10]);
        $this->getJson("/api/v1/properties/{$property->public_id}")
            ->assertJsonPath('data.ownership_evidence_reviewed', true)
            ->assertJsonPath('data.identity_checks.physically_inspected', false);
    }

    public function test_catalog_and_free_reporting(): void
    {
        $this->seed([BasePermissionsSeeder::class, UgandaMarketplaceSeeder::class]);
        $this->getJson('/api/v1/marketplace/catalog/ug')->assertOk()
            ->assertJsonPath('data.checkout_available', false)
            ->assertJsonFragment(['name' => 'Owner Plus', 'price_minor' => 10000]);
        $this->getJson('/api/v1/marketplace/catalog/KE')->assertNotFound();

        $property = Property::factory()->create(['status' => 'approved']);
        $this->actingAs(User::factory()->create());
        $report = "/api/v1/properties/{$property->public_id}/reports";
        $this->postJson($report, ['reason' => 'ownership'])->assertCreated();
        $this->postJson($report, ['reason' => 'ownership'])->assertOk();
        $this->assertDatabaseCount('property_reports', 1);
    }

    public function test_free_listing_limit_preserves_existing_listings_and_blocks_another_publication(): void
    {
        config(['marketplace.owner_limits_enabled' => true]);
        $this->seed([BasePermissionsSeeder::class, UgandaMarketplaceSeeder::class]);
        $owner = User::factory()->create();
        $reviewer = User::factory()->create();
        $reviewer->assignRole('admin');
        $attributes = ['owner_id' => $owner->id, 'country' => 'Uganda', 'is_available' => true];
        Property::factory()->count(3)->create([...$attributes, 'status' => 'approved']);
        $pending = Property::factory()->create([...$attributes, 'status' => 'pending']);

        $this->actingAs($reviewer)->postJson("/api/v1/admin/properties/{$pending->public_id}/approve")
            ->assertUnprocessable()->assertJsonValidationErrors('listing_limit');
        $this->assertSame(3, Property::query()->approved()->where('owner_id', $owner->id)->count());
    }

    public function test_booking_quote_uses_fixed_precision_and_an_active_commission_rule(): void
    {
        $this->seed(UgandaMarketplaceSeeder::class);
        config(['marketplace.booking_commission_enabled' => true]);
        $lodging = Lodging::factory()->make([
            'country' => 'Uganda', 'currency' => 'UGX', 'type' => 'hotel', 'price_per_night' => '1234.55',
        ]);
        $quotes = app(BookingQuoteService::class);
        $this->assertSame('0.00', $quotes->quote($lodging, null, 3, 1)['commission_amount']);
        MarketplaceOffer::where('code', 'hotel-lodge')->update(['active' => true]);
        $this->assertSame([
            'total_price' => '3703.65', 'price_currency' => 'UGX',
            'commission_basis_points' => 800, 'commission_amount' => '296.29',
        ], $quotes->quote($lodging, null, 3, 1));
    }

    public function test_booking_payment_verification_is_idempotent_and_rejects_a_currency_mismatch(): void
    {
        $this->seed(UgandaMarketplaceSeeder::class);
        $guest = User::factory()->create();
        $booking = Booking::factory()->create([
            'user_id' => $guest->id, 'status' => 'confirmed', 'price_currency' => 'UGX', 'total_price' => '1234.00',
        ]);
        $gateway = \Mockery::mock(MarketplacePaymentGateway::class);
        $gateway->allows('name')->andReturn('test');
        $payments = app(MarketplacePaymentService::class);
        $key = (string) Str::uuid();
        $intent = $payments->prepareBooking($booking, $guest, $key, $gateway);
        $this->assertSame($intent->id, $payments->prepareBooking($booking, $guest, $key, $gateway)->id);

        $gateway->allows('verify')->withAnyArgs()->andReturn(
            new VerifiedMarketplacePayment($intent->public_id, 'test-1', 'USD', 1234, 'paid'),
            new VerifiedMarketplacePayment($intent->public_id, 'test-1', 'UGX', 1234, 'paid'),
        );
        try {
            $payments->reconcile($intent, $gateway, 'test-1');
            $this->fail('Currency mismatch was accepted.');
        } catch (HttpException $error) {
            $this->assertSame(409, $error->getStatusCode());
            $this->assertSame('pending', $intent->fresh()->status);
        }
        $this->assertSame('paid', $payments->reconcile($intent, $gateway, 'test-1')->status);
        $this->assertSame('paid', $payments->reconcile($intent, $gateway, 'test-1')->status);

        $this->actingAs($guest)->getJson('/api/v1/marketplace/payments')->assertOk()
            ->assertJsonPath('data.0.status', 'paid');
        $this->actingAs(User::factory()->create())->getJson('/api/v1/marketplace/payments')->assertOk()
            ->assertJsonCount(0, 'data');
    }

    private function submit(string $kind, ?string $subject = null): array
    {
        return $this->post('/api/v1/marketplace/verifications', [
            'kind' => $kind, 'subject' => $subject, 'consent' => '1',
            'documents' => [UploadedFile::fake()->createWithContent('evidence.pdf', "%PDF-1.4\nprivate evidence")],
        ], ['Accept' => 'application/json'])->assertCreated()->json('data');
    }
}
