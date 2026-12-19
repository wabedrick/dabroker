<?php

namespace Tests\Feature;

use App\Models\Booking;
use App\Models\Lodging;
use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Models\User;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class MarketplaceOrganizationTest extends TestCase
{
    use RefreshDatabase;

    public function test_email_registration_accepts_marketplace_roles_and_rejects_privileged_and_broker_roles(): void
    {
        $this->seed(BasePermissionsSeeder::class);
        \Illuminate\Support\Facades\Mail::fake();
        $registration = ['name' => 'Example Owner', 'country_code' => '+256',
            'password' => 'example-passphrase', 'password_confirmation' => 'example-passphrase'];
        foreach (['buyer', 'seller', 'host', 'professional'] as $index => $role) {
            $response = $this->postJson('/api/v1/auth/register', [...$registration, 'email' => 'owner'.$index.'@example.com', 'phone' => '+25670000000'.$index, 'preferred_role' => $role]);
            $response->assertCreated();
            $this->assertEqualsCanonicalizing(array_unique(['buyer', $role]), $response->json('data.roles'));
        }
        foreach (['broker', 'traditional_broker', 'agent', 'admin', 'super_admin'] as $role) {
            $this->postJson('/api/v1/auth/register', [...$registration, 'phone' => '+256700000009', 'preferred_role' => $role])
                ->assertUnprocessable()->assertJsonValidationErrors('preferred_role');
        }
        $this->assertDatabaseCount('users', 4);
    }

    public function test_booking_chat_preserves_guest_history_and_denies_an_unauthorized_host(): void
    {
        $employee = User::factory()->create();
        $guest = User::factory()->create();
        $organization = PropertyOrganization::create(['legal_name' => 'Example Lodges', 'representative_id' => User::factory()->create()->id]);
        $lodging = Lodging::factory()->create(['host_id' => $employee->id, 'property_organization_id' => $organization->id,
            'status' => 'approved', 'is_available' => true]);
        $booking = Booking::factory()->create(['user_id' => $guest->id, 'lodging_id' => $lodging->id]);
        $path = "/api/v1/bookings/{$booking->public_id}/inquiry";
        $thread = $this->actingAs($guest)->getJson($path)->assertOk()
            ->assertJsonMissingPath('data.booking.user.email')->json('data.public_id');
        $this->getJson("/api/v1/inquiries/$thread")->assertOk();
        $this->postJson('/api/v1/bookings', [
            'lodging_id' => $lodging->public_id, 'check_in' => now()->addDays(3)->toDateString(),
            'check_out' => now()->addDays(4)->toDateString(), 'guests_count' => 1, 'rooms_count' => 1,
        ])->assertConflict();
        $this->actingAs($employee)->getJson($path)->assertForbidden();
        $this->getJson("/api/v1/bookings/{$booking->public_id}")->assertForbidden();
        $this->getJson('/api/v1/host/bookings')->assertOk()->assertJsonCount(0, 'data');
        $this->getJson("/api/v1/inquiries/$thread")->assertForbidden();
        $this->getJson('/api/v1/inquiries')->assertOk()->assertJsonCount(0, 'data');
    }

    public function test_all_legacy_broker_roles_require_transition_before_sponsoring_an_employee(): void
    {
        $representative = User::factory()->create();
        $employee = User::factory()->create();
        $org = PropertyOrganization::create(['legal_name' => 'Test Company', 'representative_id' => $representative->id]);
        $org->members()->create(['user_id' => $employee->id, 'accepted_at' => now()]);
        foreach (['broker', 'traditional_broker', 'agent'] as $name) {
            $role = \Spatie\Permission\Models\Role::findOrCreate($name, 'web');
            $representative->syncRoles($role);
            $this->actingAs($representative)->postJson('/api/v1/marketplace/verifications', [
                'kind' => 'authorization', 'subject' => $org->public_id, 'employee_id' => $employee->id,
                'consent' => true, 'documents' => [UploadedFile::fake()->createWithContent('letter.pdf', "%PDF-1.4\ntest")],
            ])->assertForbidden();
        }
        $this->assertDatabaseCount('marketplace_verifications', 0);
    }

    public function test_employee_requires_independent_review_and_revocation_removes_listing_access(): void
    {
        Storage::fake('private');
        $this->seed(BasePermissionsSeeder::class);
        $representative = User::factory()->create();
        $employee = User::factory()->create();
        $employee->givePermissionTo('admin.verify_users');
        $employee->assignRole(\Spatie\Permission\Models\Role::findOrCreate('admin', 'web'));
        $reviewer = User::factory()->create();
        $reviewer->givePermissionTo('admin.verify_users');
        $reviewer->assignRole(\Spatie\Permission\Models\Role::findOrCreate('admin', 'web'));
        $org = PropertyOrganization::create(['legal_name' => 'Example Owners Ltd', 'representative_id' => $representative->id]);
        $base = '/api/v1/marketplace';
        $members = "$base/organizations/{$org->public_id}/members";
        $this->actingAs($representative)->postJson($members, ['user_id' => $employee->id])->assertNoContent();
        $this->getJson($members)->assertJsonPath('data.0.name', $employee->name)->assertJsonPath('data.0.status', 'pending')
            ->assertJsonMissingPath('data.0.email');
        $this->actingAs($employee)->postJson("$base/organization-invitations/{$org->public_id}/accept")->assertNoContent();
        $this->actingAs($representative)->getJson($members)->assertJsonPath('data.0.status', 'accepted');
        foreach (['organization', 'authorization'] as $kind) {
            $case = $this->actingAs($representative)->post("$base/verifications", [
                'kind' => $kind, 'subject' => $org->public_id, 'employee_id' => $employee->id, 'consent' => 1,
                'documents' => [UploadedFile::fake()->createWithContent('records.pdf', "%PDF-1.4\nexample")],
            ], ['Accept' => 'application/json'])->assertCreated()->json('data');
            $review = "/api/v1/admin/marketplace/verifications/{$case['id']}";
            if ($kind === 'authorization') {
                $this->actingAs($employee)->getJson($members)->assertNotFound();
                $this->getJson("$base/organizations")->assertJsonPath('data.0.can_list', false);
                $this->patchJson($review, ['status' => 'approved'])->assertForbidden();
                $this->get("$review/documents/{$case['documents'][0]}")->assertForbidden();
            }
            $this->actingAs($reviewer)->patchJson($review, ['status' => 'approved'])->assertOk();
        }
        $this->actingAs($employee)->getJson("$base/organizations")
            ->assertJsonPath('data.0.is_representative', false)->assertJsonPath('data.0.can_list', true);
        $property = Property::factory()->create(['owner_id' => $employee->id, 'property_organization_id' => $org->id]);
        $requirements = "$base/ownership-requirements/property/{$property->public_id}";
        $this->getJson($requirements)->assertOk();
        $case = $this->postJson("$base/verifications", [
            'kind' => 'property', 'subject' => $property->public_id, 'consent' => true,
            'documents' => [UploadedFile::fake()->createWithContent('records.pdf', "%PDF-1.4\nexample")],
        ])->assertCreated()->json('data');
        $review = "/api/v1/admin/marketplace/verifications/{$case['id']}";
        $representative->givePermissionTo('admin.verify_users');
        $representative->assignRole(\Spatie\Permission\Models\Role::findOrCreate('admin', 'web'));
        $this->actingAs($representative)->get("$review/documents/{$case['documents'][0]}")->assertForbidden();
        $this->patchJson($review, ['status' => 'approved', 'location_confirmed' => true])->assertForbidden();
        $seeker = User::factory()->create();
        $thread = $this->actingAs($seeker)->postJson("/api/v1/properties/{$property->public_id}/contact",
            ['message' => 'Is the property available?'])->assertCreated()->json('data.inquiry_id');
        $url = "/api/v1/inquiries/$thread";
        $this->actingAs($employee)->getJson($url)->assertOk();
        $inquiry = \App\Models\PropertyInquiry::where('public_id', $thread)->firstOrFail();
        $message = $inquiry->messages()->firstOrFail();
        $broadcast = new \App\Events\PropertyInquiryMessageCreated($inquiry, $message);
        $notification = new \App\Notifications\PropertyInquiryReplyNotification($inquiry, $message);
        $this->assertCount(2, $broadcast->broadcastOn());
        $this->assertTrue($notification->shouldSend($employee, 'mail'));
        $this->actingAs($representative)->deleteJson("$members/{$employee->id}")->assertNoContent();
        $this->actingAs($employee)->getJson("$base/organizations")->assertJsonCount(0, 'data');
        $this->getJson($requirements)->assertForbidden();
        $this->getJson($url)->assertForbidden();
        $this->assertCount(1, $broadcast->broadcastOn());
        $this->assertFalse($notification->shouldSend($employee, 'mail'));
        $this->postJson("$url/messages", ['message' => 'Reply'])->assertForbidden();
        $this->postJson("$url/read")->assertForbidden();
        $this->getJson('/api/v1/inquiries')->assertOk()->assertJsonCount(0, 'data');
        $this->getJson('/api/v1/owner/inquiries')->assertOk()->assertJsonCount(0, 'data');
        $this->getJson('/api/v1/owner/properties')->assertOk()->assertJsonCount(0, 'data');
        $this->actingAs($seeker)->getJson($url)->assertOk();
        $this->postJson("$url/messages", ['message' => 'Follow up'])->assertConflict();
        $this->postJson("/api/v1/properties/{$property->public_id}/contact", ['message' => 'Another enquiry'])->assertConflict();
        $this->assertDatabaseCount('property_inquiries', 1);
        $this->assertDatabaseCount('property_inquiry_messages', 1);
        $this->actingAs($employee);
        $this->postJson("$base/verifications", [
            'kind' => 'property', 'subject' => $property->public_id, 'consent' => true,
            'documents' => [UploadedFile::fake()->createWithContent('records.pdf', "%PDF-1.4\nexample")],
        ])->assertForbidden();
        $this->actingAs($representative)->postJson($members, ['user_id' => $employee->id])->assertNoContent();
        $this->actingAs($employee)->getJson("$base/organizations")->assertJsonCount(0, 'data');
        $this->postJson("$base/organization-invitations/{$org->public_id}/accept")->assertNoContent();
        $this->getJson("$base/organizations")->assertJsonPath('data.0.can_list', false);
    }

    public function test_seeker_can_add_both_owner_capabilities_without_self_granting_admin_or_broker(): void
    {
        $this->seed(BasePermissionsSeeder::class);
        $user = User::factory()->create();
        $this->actingAs($user);
        $url = '/api/v1/marketplace/owner-capabilities';
        foreach (['seller', 'host', 'host', 'professional'] as $capability) {
            $this->postJson($url, compact('capability'))->assertNoContent();
        }
        foreach (['admin', 'broker'] as $capability) {
            $this->postJson($url, compact('capability'))->assertUnprocessable();
        }
        $this->assertEqualsCanonicalizing(['buyer', 'seller', 'host', 'professional'], $user->fresh()->getRoleNames()->all());
    }
}
