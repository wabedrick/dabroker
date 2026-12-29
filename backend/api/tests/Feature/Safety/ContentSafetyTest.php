<?php

namespace Tests\Feature\Safety;

use App\Actions\Safety\RemoveReportedContentAction;
use App\Models\Booking;
use App\Models\ContentReport;
use App\Models\Lodging;
use App\Models\Property;
use App\Models\PropertyInquiry;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class ContentSafetyTest extends TestCase
{
    use RefreshDatabase;

    private User $author;

    private User $reporter;

    private User $moderator;

    private Property $property;

    protected function setUp(): void
    {
        parent::setUp();
        Storage::fake('public');
        $this->seed(BasePermissionsSeeder::class);
        [$this->author, $this->reporter, $this->moderator] = User::factory()->count(3)->create();
        $this->moderator->assignRole('admin');
        $this->property = Property::factory()->create(['owner_id' => $this->author->id, 'status' => 'approved', 'is_available' => true]);
    }

    public function test_people_agree_to_the_terms_before_they_post(): void
    {
        config(['policies.enforce' => true]);
        $path = "/api/v1/properties/{$this->property->public_id}/contact";
        $this->actingAs($this->reporter, 'sanctum');
        $refused = $this->postJson($path, ['message' => 'Is it still available?'])->assertStatus(428)
            ->assertJsonPath('code', 'policy_acceptance_required');
        foreach (['ratings', 'owner/properties', 'host/lodgings', 'profile/photo'] as $other) {
            $this->postJson("/api/v1/{$other}", [])->assertStatus(428);
        }
        $this->getJson('/api/v1/inquiries')->assertOk();

        $this->postJson('/api/v1/policies/accept', ['version' => '2020-01-01'])->assertConflict();
        $version = $refused->json('policies.version');
        $this->postJson('/api/v1/policies/accept', ['version' => $version])->assertOk()->assertJsonPath('data.accepted', true);
        $this->assertDatabaseHas('policy_acceptances', ['user_id' => $this->reporter->id, 'version' => $version]);
        $this->travel(2)->minutes();
        $this->postJson($path, ['message' => 'Is it still available?'])->assertCreated();

        // New terms are asked about once the owner approves them, and then must be agreed to again.
        config(['policies.version' => '2027-06-01']);
        $this->postJson('/api/v1/ratings', [])->assertUnprocessable();
        config(['policies.approved_version' => '2027-06-01']);
        $this->postJson('/api/v1/ratings', [])->assertStatus(428);
        $this->getJson('/api/v1/policies')->assertOk()->assertJsonPath('data.accepted', false);
    }

    public function test_agreeing_at_sign_up_is_recorded(): void
    {
        $account = ['name' => 'New Person', 'email' => 'new@example.test', 'password' => 'long-password', 'password_confirmation' => 'long-password'];
        $this->postJson('/api/v1/auth/register', [...$account, 'accepted_policy_version' => 'old'])->assertJsonValidationErrors('accepted_policy_version');
        $this->postJson('/api/v1/auth/register', [...$account, 'accepted_policy_version' => config('policies.version')])->assertCreated();
        $this->assertDatabaseHas('policy_acceptances', ['user_id' => User::where('email', 'new@example.test')->value('id')]);
        $this->getJson('/api/v1/policies')->assertOk()->assertJsonPath('data.accepted', false)->assertJsonPath('data.links.privacy', url('/privacy-policy'));
    }

    public function test_every_kind_of_content_can_be_reported_once(): void
    {
        foreach ($this->subjects() as $type => $id) {
            $report = ['type' => $type, 'id' => $id, 'reason' => 'fraud', 'details' => 'Asked for a deposit.'];
            $this->actingAs($this->reporter, 'sanctum');
            // Each kind in its own minute: five a minute are allowed.
            $this->travel(2)->minutes();
            $this->postJson('/api/v1/reports', $report)->assertCreated();
            $this->postJson('/api/v1/reports', $report)->assertOk();
            $this->assertDatabaseHas('property_reports', ['subject_type' => $type, 'subject_user_id' => $this->author->id, 'status' => 'pending']);
        }
        $this->assertSame(6, ContentReport::count());
        $this->assertCount(6, $this->moderator->notifications);
    }

    public function test_reports_are_checked_limited_and_need_sign_in(): void
    {
        $report = ['type' => 'user', 'id' => $this->author->id, 'reason' => 'spam'];
        $this->postJson('/api/v1/reports', $report)->assertUnauthorized();
        $this->actingAs($this->author, 'sanctum')->postJson('/api/v1/reports', $report)->assertUnprocessable();

        $message = $this->message();
        $stranger = User::factory()->create();
        $this->actingAs($stranger, 'sanctum');
        $this->postJson('/api/v1/reports', ['type' => 'message', 'id' => $message, 'reason' => 'spam'])->assertNotFound();
        $this->postJson('/api/v1/reports', ['type' => 'user', 'id' => 'x', 'reason' => 'spam'])->assertJsonValidationErrors('id');
        $this->postJson('/api/v1/reports', ['type' => 'user', 'id' => $this->author->id, 'reason' => 'boring'])->assertJsonValidationErrors('reason');
        $this->postJson('/api/v1/reports', ['type' => 'user', 'id' => $this->author->id, 'reason' => 'other'])->assertJsonValidationErrors('details');
        $this->postJson('/api/v1/reports', $report)->assertCreated();
        $this->postJson('/api/v1/reports', $report)->assertTooManyRequests();
    }

    public function test_only_independent_administrators_see_and_decide_reports(): void
    {
        $report = $this->report('property', $this->property->public_id);
        $path = "/api/v1/admin/moderation/reports/{$report->public_id}";
        $decision = ['status' => 'resolved', 'resolution' => 'Fake listing', 'action' => 'remove_content'];
        $this->actingAs($this->reporter, 'sanctum');
        $this->getJson('/api/v1/admin/moderation/reports')->assertForbidden();
        $this->patchJson($path, $decision)->assertForbidden();
        $this->author->assignRole('admin');
        $this->actingAs($this->author->fresh(), 'sanctum')->patchJson($path, $decision)->assertForbidden();

        $this->actingAs($this->moderator, 'sanctum');
        $this->getJson('/api/v1/admin/moderation/reports')->assertOk()->assertJsonPath('data.0.content.title', $this->property->title)
            ->assertJsonPath('data.0.author.reports', 1)->assertJsonPath('data.0.reporter', $this->reporter->name);
        $this->patchJson($path, ['status' => 'under_review', 'action' => 'remove_content'])->assertUnprocessable();
        $this->patchJson($path, ['status' => 'under_review'])->assertOk();
        $this->patchJson($path, $decision)->assertOk()->assertJsonPath('data.action_taken', 'remove_content');
        $this->patchJson($path, $decision)->assertConflict();
        $this->getJson('/api/v1/admin/moderation/reports')->assertJsonCount(0, 'data');
        $this->getJson('/api/v1/admin/moderation/reports?view=closed')->assertJsonCount(1, 'data');
    }

    public function test_staff_can_remove_each_kind_of_content(): void
    {
        $this->travel(-1)->hours();
        foreach ($this->subjects() as $type => $id) {
            $this->travel(2)->minutes();
            $report = $this->report($type, $id);
            $this->actingAs($this->moderator, 'sanctum')->patchJson("/api/v1/admin/moderation/reports/{$report->public_id}",
                ['status' => 'resolved', 'resolution' => 'Breaks the rules.', 'action' => 'remove_content'])->assertOk();
            $this->assertDatabaseHas('moderation_logs', ['action' => "{$type}_report_reviewed", 'performed_by' => $this->moderator->id, 'new_status' => 'resolved']);
        }
        $this->assertSame('rejected', $this->property->fresh()->status->value);
        $this->assertSame('rejected', Lodging::sole()->status);
        $this->assertDatabaseCount('ratings', 0);
        $this->assertDatabaseCount('media', 0);
        $this->assertSame([], Storage::disk('public')->allFiles());
        $this->assertNull($this->author->fresh()->bio);
        $this->assertDatabaseHas('property_inquiry_messages', ['message' => RemoveReportedContentAction::REMOVED_MESSAGE]);
        $this->assertDatabaseHas('property_inquiries', ['message' => RemoveReportedContentAction::REMOVED_MESSAGE]);
        $this->assertCount(6, $this->author->notifications);
        $this->assertCount(6, $this->reporter->notifications);
    }

    public function test_a_suspended_person_is_signed_out_and_their_listings_disappear(): void
    {
        $token = $this->author->createToken('phone')->plainTextToken;
        $lodging = Lodging::factory()->create(['host_id' => $this->author->id, 'status' => 'approved', 'is_available' => true]);
        $report = $this->report('user', (string) $this->author->id);
        $this->actingAs($this->moderator, 'sanctum')->patchJson("/api/v1/admin/moderation/reports/{$report->public_id}",
            ['status' => 'resolved', 'resolution' => 'Scam', 'action' => 'suspend_account'])->assertOk();
        $this->assertSame('banned', $this->author->fresh()->status);

        $this->app['auth']->forgetGuards();
        $this->withToken($token)->getJson('/api/v1/profile')->assertUnauthorized();
        $this->withoutToken();
        $this->app['auth']->forgetGuards();
        $this->getJson('/api/v1/properties')->assertOk()->assertJsonCount(0, 'data');
        $this->getJson('/api/v1/lodgings')->assertOk()->assertJsonCount(0, 'data');
        $this->getJson("/api/v1/properties/{$this->property->public_id}")->assertNotFound();
        $this->getJson("/api/v1/lodgings/{$lodging->public_id}")->assertNotFound();
        $this->actingAs($this->reporter, 'sanctum')->postJson("/api/v1/properties/{$this->property->public_id}/contact", ['message' => 'Hello there'])->assertForbidden();
    }

    public function test_only_staff_who_manage_accounts_can_suspend(): void
    {
        $report = $this->report('user', (string) $this->author->id);
        $this->moderator->roles->first()->revokePermissionTo('admin.manage_users');
        $this->actingAs($this->moderator->fresh(), 'sanctum')->patchJson("/api/v1/admin/moderation/reports/{$report->public_id}",
            ['status' => 'resolved', 'resolution' => 'Scam', 'action' => 'remove_and_suspend'])->assertForbidden();
        $this->assertSame(['active', 'pending'], [$this->author->fresh()->status, $report->fresh()->status]);
        $this->assertNotNull($this->author->fresh()->bio);
    }

    public function test_a_block_stops_contact_in_both_directions_and_can_be_undone(): void
    {
        $lodging = Lodging::factory()->create(['host_id' => $this->author->id, 'status' => 'approved', 'is_available' => true]);
        $message = $this->message();
        $inquiry = PropertyInquiry::sole();
        $review = $lodging->ratings()->create(['user_id' => $this->reporter->id, 'rating' => 1, 'review' => 'Bad']);
        $this->actingAs($this->author, 'sanctum');
        $this->postJson('/api/v1/blocks', ['user_id' => $this->author->id])->assertUnprocessable();
        $this->postJson('/api/v1/blocks', ['user_id' => $this->reporter->id])->assertCreated();
        $this->postJson('/api/v1/blocks', ['user_id' => $this->reporter->id])->assertCreated();
        $this->getJson('/api/v1/blocks')->assertJsonCount(1, 'data')->assertJsonPath('data.0.name', $this->reporter->name);
        $this->postJson("/api/v1/inquiries/{$inquiry->public_id}/messages", ['message' => 'Hello again'])->assertForbidden();
        $this->getJson("/api/v1/ratings?rateable_type=lodging&rateable_id={$lodging->public_id}")->assertOk()->assertJsonCount(0, 'data');

        $this->actingAs($this->reporter, 'sanctum');
        $contact = "/api/v1/properties/{$this->property->public_id}/contact";
        $this->postJson($contact, ['message' => 'Let me in please'])->assertForbidden();
        $this->postJson("/api/v1/inquiries/{$inquiry->public_id}/messages", ['message' => 'Let me in'])->assertForbidden();
        $this->postJson('/api/v1/bookings', ['lodging_id' => $lodging->public_id, 'check_in' => now()->addDays(3)->toDateString(),
            'check_out' => now()->addDays(4)->toDateString(), 'guests_count' => 1, 'rooms_count' => 1])->assertForbidden();
        $this->postJson('/api/v1/ratings', ['rateable_type' => 'user', 'rateable_id' => $this->author->id, 'rating' => 1])->assertForbidden();
        $this->postJson("/api/v1/favorites/properties/{$this->property->public_id}")->assertForbidden();
        $this->getJson('/api/v1/properties')->assertOk()->assertJsonCount(0, 'data');
        $this->getJson('/api/v1/lodgings')->assertOk()->assertJsonCount(0, 'data');
        // Only the person who blocked can undo it.
        $this->deleteJson("/api/v1/blocks/{$this->author->id}")->assertOk();
        $this->postJson($contact, ['message' => 'Let me in please'])->assertForbidden();

        $this->actingAs($this->author, 'sanctum')->deleteJson("/api/v1/blocks/{$this->reporter->id}")->assertOk();
        $this->travel(2)->minutes();
        $this->actingAs($this->reporter, 'sanctum')->postJson($contact, ['message' => 'Thank you very much'])->assertCreated();
    }

    public function test_quoted_content_of_old_closed_reports_is_erased(): void
    {
        $report = $this->report('property', $this->property->public_id);
        $report->update(['status' => 'dismissed']);
        $open = ContentReport::create(['subject_type' => 'user', 'subject_id' => 1, 'reported_by' => $this->reporter->id, 'reason' => 'spam', 'snapshot' => ['text' => 'x']]);
        $this->travel(366)->days();
        $this->artisan('privacy:maintain')->assertSuccessful();
        $this->assertNull($report->fresh()->snapshot);
        $this->assertNull($report->fresh()->details);
        $this->assertNotNull($open->fresh()->snapshot);
    }

    /** @return array<string, string> one of each kind, all posted by the author */
    private function subjects(): array
    {
        $lodging = Lodging::factory()->create(['host_id' => $this->author->id, 'status' => 'approved']);
        $target = User::factory()->create();

        return [
            'photo' => $this->property->addMedia(UploadedFile::fake()->image('a.jpg'))->toMediaCollection('gallery')->uuid,
            'message' => $this->message(),
            'review' => (string) $target->ratings()->create(['user_id' => $this->author->id, 'rating' => 1, 'review' => 'Rude words'])->id,
            'user' => (string) $this->author->id,
            'property' => $this->property->public_id,
            'lodging' => $lodging->public_id,
        ];
    }

    private function message(): string
    {
        $theirs = Property::factory()->create(['owner_id' => $this->reporter->id, 'status' => 'pending']);
        $inquiry = PropertyInquiry::create(['property_id' => $theirs->id, 'owner_id' => $this->reporter->id, 'sender_id' => $this->author->id,
            'message' => 'Send me money', 'contact_method' => 'app']);

        return $inquiry->messages()->create(['sender_id' => $this->author->id, 'message' => 'Send me money'])->public_id;
    }

    private function report(string $type, string $id): ContentReport
    {
        $this->actingAs($this->reporter, 'sanctum')
            ->postJson('/api/v1/reports', ['type' => $type, 'id' => $id, 'reason' => 'fraud', 'details' => 'Please check.'])->assertCreated();

        return ContentReport::latest('id')->first();
    }

    public function test_both_sides_of_a_conversation_know_whom_they_can_block(): void
    {
        $inquiry = PropertyInquiry::create([
            'property_id' => $this->property->id, 'owner_id' => $this->author->id, 'sender_id' => $this->reporter->id,
            'contact_method' => 'app', 'contact_value' => 'chat', 'message' => 'Hello', 'status' => 'open',
        ]);
        foreach ([$this->reporter, $this->author] as $side) {
            $response = $this->actingAs($side, 'sanctum')->getJson("/api/v1/inquiries/{$inquiry->public_id}")->assertOk()
                ->assertJsonPath('data.owner.id', $this->author->id)->assertJsonPath('data.sender.id', $this->reporter->id);
            $this->assertStringNotContainsString($this->author->email, $response->getContent());
        }

        $lodging = Lodging::factory()->create(['host_id' => $this->author->id]);
        $booking = Booking::factory()->create(['lodging_id' => $lodging->id, 'user_id' => $this->reporter->id, 'status' => 'confirmed']);
        $response = $this->actingAs($this->reporter, 'sanctum')->getJson("/api/v1/bookings/{$booking->public_id}/inquiry")->assertOk()
            ->assertJsonPath('data.owner.id', $this->author->id)->assertJsonPath('data.sender.id', $this->reporter->id);
        $this->assertStringNotContainsString($this->author->email, $response->getContent());
    }
}
