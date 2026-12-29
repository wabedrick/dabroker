<?php

namespace App\Actions\Safety;

use App\Data\ReportSubject;
use App\Enums\PropertyStatus;
use App\Models\Lodging;
use App\Models\LodgingRoom;
use App\Models\Property;
use App\Models\PropertyInquiryMessage;
use App\Models\Rating;
use App\Models\Room;
use App\Models\User;
use Illuminate\Support\Str;
use Spatie\MediaLibrary\MediaCollections\Models\Media;

/**
 * Finds what someone wants to report and copies what it says now, because its
 * author may change or delete it before staff look. A message can be reported
 * only by the people in that conversation.
 */
class FindReportSubjectAction
{
    private const EXCERPT = 1000;

    public function __invoke(User $reporter, string $type, string $id): ReportSubject
    {
        return match ($type) {
            'property' => $this->property(Property::where('public_id', $id)->firstOrFail()),
            'lodging' => $this->lodging(Lodging::where('public_id', $id)->firstOrFail()),
            'photo' => $this->photo(Media::where('uuid', $id)->firstOrFail()),
            'user' => $this->person(User::whereKey((int) $id)->firstOrFail()),
            'message' => $this->message($reporter, PropertyInquiryMessage::with('inquiry')->where('public_id', $id)->firstOrFail()),
            'review' => $this->review(Rating::whereKey((int) $id)->firstOrFail()),
            default => abort(422, 'This cannot be reported.'),
        };
    }

    private function property(Property $property): ReportSubject
    {
        abort_unless($property->status === PropertyStatus::Approved, 404);

        return new ReportSubject('property', $property->id, $property->owner_id, $property->title,
            $this->excerpt($property->description), $property->public_id, $property->id);
    }

    private function lodging(Lodging $lodging): ReportSubject
    {
        abort_unless($lodging->status === 'approved', 404);

        return new ReportSubject('lodging', $lodging->id, $lodging->host_id, $lodging->title,
            $this->excerpt($lodging->description), $lodging->public_id);
    }

    private function photo(Media $photo): ReportSubject
    {
        $model = $photo->model;
        [$owner, $title] = match (true) {
            $model instanceof Property => [$model->owner_id, $model->title],
            $model instanceof Lodging => [$model->host_id, $model->title],
            $model instanceof Room => [$model->property?->owner_id, $model->property?->title],
            $model instanceof LodgingRoom => [$model->lodging?->host_id, $model->lodging?->title],
            $model instanceof User && $photo->collection_name === 'avatar' => [$model->id, "Profile photo of {$model->name}"],
            default => abort(404),
        };

        return new ReportSubject('photo', $photo->id, $owner, "Photo: {$title}", null, $photo->uuid, imageUrl: $photo->getUrl());
    }

    private function person(User $user): ReportSubject
    {
        return new ReportSubject('user', $user->id, $user->id, $user->name, $this->excerpt($user->bio), (string) $user->id);
    }

    private function message(User $reporter, PropertyInquiryMessage $message): ReportSubject
    {
        abort_unless(in_array($reporter->id, [$message->inquiry->sender_id, $message->inquiry->owner_id], true), 404);

        return new ReportSubject('message', $message->id, $message->sender_id, 'Message', $this->excerpt($message->message), $message->public_id);
    }

    private function review(Rating $review): ReportSubject
    {
        return new ReportSubject('review', $review->id, $review->user_id, "Review ({$review->rating}/5)", $this->excerpt($review->review), (string) $review->id);
    }

    private function excerpt(?string $text): ?string
    {
        return $text === null ? null : Str::limit($text, self::EXCERPT);
    }
}
