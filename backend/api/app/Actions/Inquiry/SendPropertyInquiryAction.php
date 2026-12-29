<?php

namespace App\Actions\Inquiry;

use App\Enums\PropertyStatus;
use App\Models\Property;
use App\Models\PropertyInquiry;
use App\Models\User;
use App\Notifications\NewPropertyInquiryNotification;
use App\Services\ListingPromotionService;
use App\Services\UserBlocks;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;

/**
 * Starts a conversation with an approved listing's owner. The first message
 * is stored with the conversation, and nothing is kept if either write fails.
 */
final class SendPropertyInquiryAction
{
    public function __construct(
        private ListingPromotionService $promotions,
        private ReplyToInquiryAction $reply,
        private UserBlocks $userBlocks,
    ) {}

    /** @param  array{message: string, metadata?: ?array, contact_method?: ?string, contact_value?: ?string}  $data */
    public function __invoke(User $sender, Property $property, array $data): PropertyInquiry
    {
        abort_if($property->status !== PropertyStatus::Approved, 422, 'Only approved properties can be contacted.');
        abort_if($property->owner_id === $sender->id, 422, 'You cannot contact your own listing.');
        $this->userBlocks->assertCanInteract($sender->id, $property->owner_id);

        $contactMethod = $data['contact_method'] ?? 'app';
        $contactValue = $contactMethod === 'app' ? null : ($data['contact_value'] ?? $sender->{$contactMethod});

        $inquiry = DB::transaction(function () use ($property, $sender, $data, $contactMethod, $contactValue) {
            if ($contactMethod === 'app') {
                // Serialize first contacts even when there is no inquiry row to lock yet.
                Property::whereKey($property->id)->lockForUpdate()->firstOrFail(['id']);
                $existing = PropertyInquiry::visibleInInbox()
                    ->where('property_id', $property->id)
                    ->where('owner_id', $property->owner_id)
                    ->where('sender_id', $sender->id)
                    ->where('contact_method', 'app')
                    ->where('status', '!=', PropertyInquiry::STATUS_CLOSED)
                    ->latest('id')->first();
                if ($existing) {
                    ($this->reply)($sender, $existing, $data);

                    return $existing;
                }
            }

            $message = [
                'sender_id' => $sender->id,
                'message' => $data['message'],
                'metadata' => $data['metadata'] ?? null,
            ];
            $inquiry = PropertyInquiry::create([
                ...$message,
                'property_id' => $property->id,
                'owner_id' => $property->owner_id,
                'contact_method' => $contactMethod,
                'contact_value' => $contactValue,
                'status' => PropertyInquiry::STATUS_OPEN,
                'buyer_read_at' => now(),
            ]);
            $inquiry->messages()->create($message);
            abort_unless($inquiry->managerHasAccess(), 409, 'The listing currently has no authorized contact.');
            $property->owner->notify(new NewPropertyInquiryNotification($inquiry));
            $this->promotions->record($property, 'enquiries', $sender->id);

            return $inquiry;
        }, 3);

        Log::info('property_inquiry.submitted', [
            'inquiry_id' => $inquiry->public_id,
            'property_id' => $property->public_id,
            'sender_id' => $sender->id,
        ]);

        return $inquiry;
    }
}
