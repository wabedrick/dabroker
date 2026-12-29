<?php

namespace App\Actions\Inquiry;

use App\Events\PropertyInquiryMessageCreated;
use App\Models\PropertyInquiry;
use App\Models\PropertyInquiryMessage;
use App\Models\User;
use App\Notifications\PropertyInquiryReplyNotification;
use App\Services\UserBlocks;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Log;

/**
 * Adds a message from the buyer or the owner, marks the conversation unread
 * for the other side, and tells them.
 */
final class ReplyToInquiryAction
{
    public function __construct(private readonly UserBlocks $userBlocks) {}

    /** @param  array{message: string, metadata?: ?array}  $data */
    public function __invoke(User $author, PropertyInquiry $inquiry, array $data): PropertyInquiryMessage
    {
        abort_if($author->id !== $inquiry->owner_id && $author->id !== $inquiry->sender_id, 403, 'You do not have access to this inquiry.');
        $fromOwner = $author->id === $inquiry->owner_id;
        $this->userBlocks->assertCanInteract($inquiry->owner_id, $inquiry->sender_id);
        abort_unless($inquiry->managerHasAccess(), $fromOwner ? 403 : 409, 'The listing currently has no authorized contact.');

        $message = DB::transaction(function () use ($inquiry, $author, $data, $fromOwner) {
            $message = $inquiry->messages()->create([
                'sender_id' => $author->id,
                'message' => $data['message'],
                'metadata' => $data['metadata'] ?? null,
            ]);

            $inquiry->forceFill($fromOwner
                ? ['status' => PropertyInquiry::STATUS_RESPONDED, 'responded_at' => now(), 'read_at' => now(), 'buyer_read_at' => null]
                : ['status' => PropertyInquiry::STATUS_OPEN, 'read_at' => null, 'buyer_read_at' => now()]
            )->save();

            return $message;
        });

        $recipient = $fromOwner ? $inquiry->sender : $inquiry->owner;
        $recipient?->notify(new PropertyInquiryReplyNotification(
            $inquiry->loadMissing('property'),
            $message->load('sender:id,name,preferred_role')
        ));

        PropertyInquiryMessageCreated::dispatch($inquiry, $message);

        Log::info('property_inquiry.message_sent', [
            'inquiry_id' => $inquiry->public_id,
            'message_id' => $message->public_id,
            'sender_id' => $author->id,
        ]);

        return $message;
    }
}
