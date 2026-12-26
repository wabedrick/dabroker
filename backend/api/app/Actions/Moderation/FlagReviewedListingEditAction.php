<?php

namespace App\Actions\Moderation;

use App\Enums\PropertyStatus;
use App\Models\Lodging;
use App\Models\ModerationLog;
use App\Models\Property;
use App\Models\User;
use App\Notifications\AccountNotification;

/**
 * Tells staff when a listing they approved no longer shows what they approved.
 * The listing stays public; the moderation log keeps the old and new values.
 * Automatically published listings are skipped, because nobody reviewed them.
 */
class FlagReviewedListingEditAction
{
    private const FIELDS = [
        'title', 'description', 'type', 'category', 'currency', 'video_url', 'virtual_tour_url',
        'country', 'city', 'address', 'latitude', 'longitude',
    ];

    private const PRICE_FIELDS = ['price', 'price_per_night'];

    /** A price that at least doubles or halves is no longer the offer staff saw. */
    private const PRICE_FACTOR = 2;

    /** Call with the edits filled in but not yet saved. */
    public function forChanges(Property|Lodging $listing, ?User $editor): void
    {
        $changed = array_filter(self::FIELDS, fn (string $field) => $listing->isDirty($field));
        foreach (self::PRICE_FIELDS as $field) {
            if ($listing->isDirty($field) && $this->isLargePriceChange((float) $listing->getOriginal($field), (float) $listing->getAttribute($field))) {
                $changed[] = $field;
            }
        }
        if ($changed === []) {
            return;
        }
        $this->flag($listing, $editor,
            array_intersect_key($listing->getOriginal(), array_flip($changed)), $listing->only($changed));
    }

    public function forNewPhoto(Property|Lodging $listing, string $photoId, ?User $editor): void
    {
        $this->flag($listing, $editor, [], ['photo_added' => $photoId]);
    }

    /**
     * @param  array<string, mixed>  $old
     * @param  array<string, mixed>  $new
     */
    private function flag(Property|Lodging $listing, ?User $editor, array $old, array $new): void
    {
        $status = $listing->status instanceof PropertyStatus ? $listing->status->value : $listing->status;
        if ($status !== 'approved' || $listing->approved_by === null) {
            return;
        }
        ModerationLog::create([
            'moderatable_type' => $listing::class,
            'moderatable_id' => $listing->id,
            'moderatable_public_id' => $listing->public_id,
            'performed_by' => $editor?->id,
            'action' => 'edited_after_approval',
            'previous_status' => $status,
            'new_status' => $status,
            'old_values' => $old,
            'new_values' => $new,
        ]);
        $isProperty = $listing instanceof Property;
        AccountNotification::staff(new AccountNotification(
            'listing.edited', ($isProperty ? 'Property' : 'Lodging').' edited after approval',
            "\"{$listing->title}\" was changed after it was approved. It is still public. Check that it is still acceptable.",
            AccountNotification::target($isProperty ? 'property_review' : 'lodging_review', $listing->public_id),
        ), exceptUserId: $editor?->id, skipUnread: true);
    }

    private function isLargePriceChange(float $old, float $new): bool
    {
        return $new >= $old * self::PRICE_FACTOR || $new * self::PRICE_FACTOR <= $old;
    }
}
