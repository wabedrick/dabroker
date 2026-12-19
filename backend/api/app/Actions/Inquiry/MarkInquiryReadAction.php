<?php

namespace App\Actions\Inquiry;

use App\Models\PropertyInquiry;
use App\Models\User;

/** Records that the buyer or the owner has now seen the conversation. */
final class MarkInquiryReadAction
{
    public function __invoke(User $reader, PropertyInquiry $inquiry): void
    {
        $updates = [];
        if ($reader->id === $inquiry->owner_id && is_null($inquiry->read_at)) {
            $updates['read_at'] = now();
        }
        if ($reader->id === $inquiry->sender_id && is_null($inquiry->buyer_read_at)) {
            $updates['buyer_read_at'] = now();
        }
        if ($updates !== []) {
            $inquiry->forceFill($updates)->save();
        }
    }
}
