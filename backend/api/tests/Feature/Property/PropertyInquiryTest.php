<?php

namespace Tests\Feature\Property;

use App\Enums\PropertyStatus;
use App\Events\PropertyInquiryMessageCreated;
use App\Models\Property;
use App\Models\PropertyInquiry;
use App\Models\PropertyInquiryMessage;
use App\Models\User;
use App\Notifications\NewPropertyInquiryNotification;
use App\Notifications\PropertyInquiryReplyNotification;
use Database\Seeders\BasePermissionsSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Event;
use Illuminate\Support\Facades\Notification;
use Tests\TestCase;

class PropertyInquiryTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();

        $this->seed(BasePermissionsSeeder::class);
        Notification::fake();
    }

    public function test_buyer_can_contact_owner_of_approved_property(): void
    {
        $owner = User::factory()->create(['preferred_role' => 'seller']);
        $owner->assignRole('seller');
        $owner->givePermissionTo('messaging.initiate');

        $property = Property::factory()->for($owner, 'owner')->create([
            'status' => PropertyStatus::Approved,
        ]);

        $buyer = User::factory()->create(['preferred_role' => 'buyer']);
        $buyer->assignRole('buyer');

        $payload = [
            'message' => 'I would like to schedule a viewing next week.',
            'contact_method' => 'email',
            'contact_value' => 'buyer@example.com',
        ];

        $response = $this->actingAs($buyer, 'sanctum')
            ->postJson("/api/v1/properties/{$property->public_id}/contact", $payload);

        $response->assertCreated()
            ->assertJsonPath('message', 'Inquiry sent to property owner.');

        $this->assertDatabaseHas('property_inquiries', [
            'owner_id' => $owner->id,
            'sender_id' => $buyer->id,
            'property_id' => $property->id,
        ]);

        Notification::assertSentTo($owner, NewPropertyInquiryNotification::class);
    }

    public function test_app_chats_keep_contact_details_private_and_phone_requests_use_phone(): void
    {
        $property = Property::factory()->create(['status' => PropertyStatus::Approved]);
        $buyer = User::factory()->create(['phone' => '+256700001234']);
        $this->actingAs($buyer, 'sanctum');
        $url = "/api/v1/properties/{$property->public_id}/contact";
        $first = $this->postJson($url, ['message' => 'May I arrange a viewing?'])->assertCreated();
        $inquiry = PropertyInquiry::where('public_id', $first->json('data.inquiry_id'))->firstOrFail();
        $this->assertNull($inquiry->contact_value);
        Notification::assertSentTo($property->owner, NewPropertyInquiryNotification::class,
            fn ($notice) => $notice->toArray($property->owner)['contact_value'] === null);
        $this->postJson($url, ['message' => 'Please call.', 'contact_method' => 'phone'])->assertCreated();
        $this->assertDatabaseHas('property_inquiries', ['contact_method' => 'phone', 'contact_value' => $buyer->phone]);

        $inquiry->update(['contact_value' => $buyer->email]);
        $this->actingAs($property->owner, 'sanctum')->getJson("/api/v1/inquiries/{$inquiry->public_id}")
            ->assertOk()->assertJsonPath('data.contact_value', null)->assertDontSee($buyer->email);
    }

    public function test_repeated_app_contact_uses_the_same_chat_and_ignores_empty_duplicates(): void
    {
        $property = Property::factory()->create(['status' => PropertyStatus::Approved]);
        $buyer = User::factory()->create();
        $this->actingAs($buyer, 'sanctum');
        $url = "/api/v1/properties/{$property->public_id}/contact";
        $id = $this->postJson($url, ['message' => 'First'])->assertCreated()->json('data.inquiry_id');
        $empty = PropertyInquiry::sole()->replicate(['public_id']);
        $empty->save();
        $this->postJson($url, ['message' => 'Second'])->assertCreated()->assertJsonPath('data.inquiry_id', $id);
        $this->getJson('/api/v1/inquiries')->assertOk()->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.public_id', $id);
        $this->getJson("/api/v1/inquiries/$id")->assertOk()->assertJsonCount(2, 'data.messages');

        $this->actingAs(User::factory()->create(), 'sanctum')
            ->postJson($url, ['message' => 'Other buyer'])->assertCreated();
        $this->actingAs($property->owner, 'sanctum')
            ->getJson('/api/v1/owner/inquiries')->assertOk()->assertJsonCount(2, 'data');
    }

    public function test_initial_message_failure_rolls_back_the_conversation(): void
    {
        $property = Property::factory()->create(['status' => PropertyStatus::Approved]);
        PropertyInquiryMessage::creating(function () {
            throw new \RuntimeException('Simulated message storage failure');
        });
        $this->actingAs(User::factory()->create(), 'sanctum')
            ->postJson("/api/v1/properties/{$property->public_id}/contact", ['message' => 'Viewing request'])
            ->assertStatus(500);
        $this->assertDatabaseCount('property_inquiries', 0);
        $this->assertDatabaseCount('property_inquiry_messages', 0);
        Notification::assertNothingSent();
    }

    public function test_owner_cannot_contact_their_own_property(): void
    {
        $owner = User::factory()->create(['preferred_role' => 'seller']);
        $owner->assignRole('seller');
        $owner->givePermissionTo('messaging.initiate');

        $property = Property::factory()->for($owner, 'owner')->create([
            'status' => PropertyStatus::Approved,
        ]);

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/properties/{$property->public_id}/contact", [
                'message' => 'Owner trying to contact own listing.',
            ])
            ->assertStatus(422);
    }

    public function test_cannot_contact_pending_property(): void
    {
        $owner = User::factory()->create(['preferred_role' => 'seller']);
        $owner->assignRole('seller');

        $property = Property::factory()->for($owner, 'owner')->create([
            'status' => PropertyStatus::Pending,
        ]);

        $buyer = User::factory()->create(['preferred_role' => 'buyer']);
        $buyer->assignRole('buyer');

        $this->actingAs($buyer, 'sanctum')
            ->postJson("/api/v1/properties/{$property->public_id}/contact", [
                'message' => 'Interested buyer awaiting approval.',
            ])
            ->assertStatus(422);
    }

    public function test_owner_and_buyer_can_exchange_messages(): void
    {
        $owner = User::factory()->create(['preferred_role' => 'seller']);
        $owner->assignRole('seller');
        $owner->givePermissionTo('messaging.initiate');

        $property = Property::factory()->for($owner, 'owner')->create([
            'status' => PropertyStatus::Approved,
        ]);

        $buyer = User::factory()->create(['preferred_role' => 'buyer']);
        $buyer->assignRole('buyer');

        $this->actingAs($buyer, 'sanctum')
            ->postJson("/api/v1/properties/{$property->public_id}/contact", [
                'message' => 'Initial outreach.',
            ])
            ->assertCreated();

        $inquiry = PropertyInquiry::first();

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/inquiries/{$inquiry->public_id}/messages", [
                'message' => 'Thanks for reaching out!'
            ])
            ->assertCreated()
            ->assertJsonPath('data.message', 'Thanks for reaching out!');

        $inquiry->refresh();

        $this->assertNotNull($inquiry->responded_at);
        $this->assertEquals(PropertyInquiry::STATUS_RESPONDED, $inquiry->status);
        $this->assertNull($inquiry->buyer_read_at);

        Notification::assertSentTo($buyer, PropertyInquiryReplyNotification::class);

        $this->actingAs($buyer, 'sanctum')
            ->postJson("/api/v1/inquiries/{$inquiry->public_id}/messages", [
                'message' => 'Great, looking forward to it.'
            ])
            ->assertCreated();

        $inquiry->refresh();

        $this->assertNull($inquiry->read_at);
        $this->assertEquals(PropertyInquiry::STATUS_OPEN, $inquiry->status);
        $this->assertNotNull($inquiry->buyer_read_at);

        Notification::assertSentTo($owner, PropertyInquiryReplyNotification::class);

        $this->assertDatabaseCount('property_inquiry_messages', 3);
    }

    public function test_opening_or_marking_a_conversation_records_who_has_read_it(): void
    {
        $owner = User::factory()->create(['preferred_role' => 'seller']);
        $owner->assignRole('seller');
        $property = Property::factory()->for($owner, 'owner')->create(['status' => PropertyStatus::Approved]);
        $buyer = User::factory()->create(['preferred_role' => 'buyer']);
        $buyer->assignRole('buyer');
        $this->actingAs($buyer, 'sanctum')
            ->postJson("/api/v1/properties/{$property->public_id}/contact", ['message' => 'Is it available?'])->assertCreated();
        $inquiry = PropertyInquiry::firstOrFail();
        $this->assertNull($inquiry->read_at);

        $this->actingAs($owner, 'sanctum')->getJson("/api/v1/inquiries/{$inquiry->public_id}")->assertOk();
        $this->assertNotNull($inquiry->fresh()->read_at);

        $this->postJson("/api/v1/inquiries/{$inquiry->public_id}/messages", ['message' => 'Yes it is.'])->assertCreated();
        $this->assertNull($inquiry->fresh()->buyer_read_at);
        $this->actingAs($buyer, 'sanctum')->postJson("/api/v1/inquiries/{$inquiry->public_id}/read")
            ->assertOk()->assertJsonPath('message', 'Conversation marked as read.');
        $this->assertNotNull($inquiry->fresh()->buyer_read_at);

        $this->actingAs(User::factory()->create(), 'sanctum')->postJson("/api/v1/inquiries/{$inquiry->public_id}/read")->assertForbidden();
        $this->getJson("/api/v1/inquiries/{$inquiry->public_id}")->assertForbidden();
    }

    public function test_other_users_cannot_reply_to_inquiry(): void
    {
        $owner = User::factory()->create(['preferred_role' => 'seller']);
        $owner->assignRole('seller');
        $owner->givePermissionTo('messaging.initiate');

        $property = Property::factory()->for($owner, 'owner')->create([
            'status' => PropertyStatus::Approved,
        ]);

        $buyer = User::factory()->create(['preferred_role' => 'buyer']);
        $buyer->assignRole('buyer');

        $this->actingAs($buyer, 'sanctum')
            ->postJson("/api/v1/properties/{$property->public_id}/contact", [
                'message' => 'Initial outreach.',
            ])
            ->assertCreated();

        $inquiry = PropertyInquiry::first();

        $stranger = User::factory()->create();

        $this->actingAs($stranger, 'sanctum')
            ->postJson("/api/v1/inquiries/{$inquiry->public_id}/messages", [
                'message' => 'Bad actor reply',
            ])
            ->assertForbidden();
    }

    public function test_message_creation_dispatches_broadcast_event(): void
    {
        Event::fake([PropertyInquiryMessageCreated::class]);

        $owner = User::factory()->create(['preferred_role' => 'seller']);
        $owner->assignRole('seller');
        $owner->givePermissionTo('messaging.initiate');

        $property = Property::factory()->for($owner, 'owner')->create([
            'status' => PropertyStatus::Approved,
        ]);

        $buyer = User::factory()->create(['preferred_role' => 'buyer']);
        $buyer->assignRole('buyer');

        $this->actingAs($buyer, 'sanctum')
            ->postJson("/api/v1/properties/{$property->public_id}/contact", [
                'message' => 'Initial outreach.',
            ])
            ->assertCreated();

        $inquiry = PropertyInquiry::first();

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/inquiries/{$inquiry->public_id}/messages", [
                'message' => 'Broadcast check'
            ])
            ->assertCreated();

        Event::assertDispatched(PropertyInquiryMessageCreated::class, function ($event) use ($inquiry) {
            return $event->inquiry->is($inquiry)
                && $event->message->message === 'Broadcast check';
        });
    }

    public function test_reply_notification_respects_email_preferences(): void
    {
        $owner = User::factory()->create(['preferred_role' => 'seller']);
        $owner->assignRole('seller');
        $owner->givePermissionTo('messaging.initiate');

        $property = Property::factory()->for($owner, 'owner')->create([
            'status' => PropertyStatus::Approved,
        ]);

        $buyer = User::factory()->create([
            'preferred_role' => 'buyer',
            'notification_preferences' => [
                'inquiries' => ['push' => true, 'email' => true],
                'favorites' => ['push' => true, 'email' => false],
            ],
        ]);
        $buyer->assignRole('buyer');

        $this->actingAs($buyer, 'sanctum')
            ->postJson("/api/v1/properties/{$property->public_id}/contact", [
                'message' => 'Initial outreach.',
            ])
            ->assertCreated();

        $inquiry = PropertyInquiry::first();

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/inquiries/{$inquiry->public_id}/messages", [
                'message' => 'First follow up'
            ])
            ->assertCreated();

        Notification::assertSentTo($buyer, PropertyInquiryReplyNotification::class, function ($notification, $channels) {
            $this->assertContains('database', $channels);
            $this->assertContains('mail', $channels);
            $this->assertContains('broadcast', $channels);

            return true;
        });

        Notification::fake();

        $buyer->forceFill([
            'notification_preferences' => [
                'inquiries' => ['push' => true, 'email' => false],
                'favorites' => ['push' => true, 'email' => false],
            ],
        ])->save();

        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/inquiries/{$inquiry->public_id}/messages", [
                'message' => 'Second follow up'
            ])
            ->assertCreated();

        Notification::assertSentTo($buyer, PropertyInquiryReplyNotification::class, function ($notification, $channels) {
            $this->assertContains('database', $channels);
            $this->assertContains('broadcast', $channels);
            $this->assertNotContains('mail', $channels);

            return true;
        });
    }
}
