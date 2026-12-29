<?php

namespace App\Actions\Safety;

use App\Data\ReportSubject;
use App\Models\ContentReport;
use App\Models\User;
use App\Notifications\AccountNotification;

/**
 * Files a report and alerts staff. Each person can hold one report about the
 * same thing; returns false when theirs already exists.
 */
class ReportContentAction
{
    public function __invoke(User $reporter, ReportSubject $subject, string $reason, ?string $details): bool
    {
        abort_if($subject->authorId === $reporter->id, 422, 'You cannot report yourself or something you posted.');

        $report = ContentReport::firstOrCreate(
            ['subject_type' => $subject->type, 'subject_id' => $subject->id, 'reported_by' => $reporter->id],
            ['property_id' => $subject->propertyId, 'subject_user_id' => $subject->authorId, 'reason' => $reason,
                'details' => $details, 'snapshot' => $subject->snapshot(), 'status' => 'pending'],
        );

        if ($report->wasRecentlyCreated) {
            $listing = in_array($subject->type, ['property', 'lodging'], true);
            AccountNotification::staff(new AccountNotification(
                'moderation.report', $listing ? 'Listing reported' : ucfirst($subject->type).' reported',
                ($listing ? "\"{$subject->title}\"" : 'A '.$subject->type)." was reported ({$reason}).",
                AccountNotification::target('report', $report->public_id),
            ), exceptUserId: $reporter->id);
        }

        return $report->wasRecentlyCreated;
    }
}
