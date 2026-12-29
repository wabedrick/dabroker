<?php

namespace App\Actions\Safety;

use App\Actions\Lodging\RejectLodgingAction;
use App\Actions\Property\RejectPropertyAction;
use App\Models\ContentReport;
use App\Models\Lodging;
use App\Models\Property;
use App\Models\PropertyInquiry;
use App\Models\PropertyInquiryMessage;
use App\Models\Rating;
use App\Models\User;
use App\Notifications\AccountNotification;
use Spatie\MediaLibrary\MediaCollections\Models\Media;

/**
 * Takes reported content away from everyone and tells its author why. Listings
 * are hidden, and only staff can publish them again. Does nothing when the
 * content is already gone.
 */
class RemoveReportedContentAction
{
    public const REMOVED_MESSAGE = 'This message was removed by DaBroker because it broke our Community Guidelines.';

    public function __construct(
        private readonly RejectPropertyAction $rejectPropertyAction,
        private readonly RejectLodgingAction $rejectLodgingAction,
    ) {}

    public function __invoke(User $moderator, ContentReport $report, string $reason): void
    {
        match ($report->subject_type) {
            'property' => $this->hideProperty($moderator, $report->subject_id, $reason),
            'lodging' => $this->hideLodging($moderator, $report->subject_id, $reason),
            'photo' => Media::find($report->subject_id)?->delete(),
            'user' => $this->clearProfile($report->subject_id),
            'message' => $this->removeMessage($report->subject_id),
            'review' => Rating::whereKey($report->subject_id)->delete(),
        };

        // Rejecting a listing already tells its owner.
        if (! in_array($report->subject_type, ['property', 'lodging'], true)) {
            $what = ['photo' => 'A photo you posted', 'user' => 'Your profile photo and bio', 'message' => 'A message you sent', 'review' => 'A review you wrote'][$report->subject_type];
            AccountNotification::send(User::find($report->subject_user_id), new AccountNotification(
                'moderation.content_removed', 'Content removed', "{$what} broke our Community Guidelines and was removed. {$reason}",
            ));
        }
    }

    private function hideProperty(User $moderator, int $id, string $reason): void
    {
        if ($property = Property::whereKey($id)->lockForUpdate()->first()) {
            ($this->rejectPropertyAction)($moderator, $property, $reason);
        }
    }

    private function hideLodging(User $moderator, int $id, string $reason): void
    {
        if ($lodging = Lodging::whereKey($id)->lockForUpdate()->first()) {
            ($this->rejectLodgingAction)($moderator, $lodging, $reason);
        }
    }

    private function clearProfile(int $id): void
    {
        $user = User::find($id);
        $user?->update(['bio' => null]);
        $user?->clearMediaCollection('avatar');
    }

    private function removeMessage(int $id): void
    {
        if (! $message = PropertyInquiryMessage::find($id)) {
            return;
        }
        // The first message is stored on the conversation as well.
        PropertyInquiry::whereKey($message->property_inquiry_id)->where('sender_id', $message->sender_id)
            ->where('message', $message->message)->update(['message' => self::REMOVED_MESSAGE, 'metadata' => null]);
        $message->update(['message' => self::REMOVED_MESSAGE, 'metadata' => null]);
    }
}
