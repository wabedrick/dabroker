<?php

namespace App\Actions\Safety;

use App\Actions\User\BanUserAction;
use App\Models\ContentReport;
use App\Models\Lodging;
use App\Models\ModerationLog;
use App\Models\Property;
use App\Models\PropertyInquiryMessage;
use App\Models\PropertyOrganization;
use App\Models\Rating;
use App\Models\User;
use App\Notifications\AccountNotification;
use Illuminate\Support\Facades\DB;
use Spatie\MediaLibrary\MediaCollections\Models\Media;

/**
 * Moves a report on or closes it, with what staff did about it. The reviewer
 * must be independent of the reporter, the author and the listing's
 * organization. Closed reports stay closed.
 */
class ReviewContentReportAction
{
    /** Each action a moderator can take, and what it does. */
    public const ACTIONS = ['none', 'remove_content', 'suspend_account', 'remove_and_suspend'];

    private const LOGGED_AS = [
        'property' => Property::class, 'lodging' => Lodging::class, 'photo' => Media::class,
        'user' => User::class, 'message' => PropertyInquiryMessage::class, 'review' => Rating::class,
    ];

    public function __construct(
        private readonly RemoveReportedContentAction $removeReportedContentAction,
        private readonly BanUserAction $banUserAction,
    ) {}

    public function __invoke(User $reviewer, string $reportId, string $status, ?string $resolution, string $action = 'none'): ContentReport
    {
        return DB::transaction(function () use ($reviewer, $reportId, $status, $resolution, $action): ContentReport {
            $report = ContentReport::where('public_id', $reportId)->lockForUpdate()->firstOrFail();
            $this->ensureIndependent($reviewer, $report);
            abort_if(in_array($report->status, ContentReport::CLOSED, true), 409, 'This report is already closed.');
            abort_if($action !== 'none' && $status !== 'resolved', 422, 'Resolve the report to remove content or suspend an account.');

            if (in_array($action, ['remove_content', 'remove_and_suspend'], true)) {
                ($this->removeReportedContentAction)($reviewer, $report, (string) $resolution);
            }
            if (in_array($action, ['suspend_account', 'remove_and_suspend'], true)) {
                $this->suspend($reviewer, $report);
            }

            $previous = $report->status;
            $report->update(['status' => $status, 'resolution' => $resolution, 'action_taken' => $action,
                'reviewed_by' => $reviewer->id, 'reviewed_at' => now()]);
            ModerationLog::create([
                'moderatable_type' => self::LOGGED_AS[$report->subject_type], 'moderatable_id' => $report->subject_id,
                'moderatable_public_id' => $report->snapshot['public_id'] ?? null, 'performed_by' => $reviewer->id,
                'action' => $report->subject_type.'_report_reviewed', 'previous_status' => $previous, 'new_status' => $status,
                'reason' => $resolution, 'meta' => ['report_id' => $report->public_id, 'action_taken' => $action],
            ]);
            if (in_array($status, ContentReport::CLOSED, true)) {
                AccountNotification::send(User::find($report->reported_by), new AccountNotification(
                    'moderation.report_closed', 'We reviewed your report',
                    $action === 'none' ? 'Thank you. We looked into your report and did not need to remove anything.' : 'Thank you. We looked into your report and took action.',
                ));
            }

            return $report;
        });
    }

    private function ensureIndependent(User $reviewer, ContentReport $report): void
    {
        abort_if(in_array((int) $reviewer->id, [(int) $report->reported_by, (int) $report->subject_user_id], true),
            403, 'An independent reviewer is required.');
        $listing = match ($report->subject_type) {
            'property' => Property::withTrashed()->find($report->subject_id),
            'lodging' => Lodging::withTrashed()->find($report->subject_id),
            default => null,
        };
        abort_if($listing?->property_organization_id
            && PropertyOrganization::whereKey($listing->property_organization_id)->affiliatedWith($reviewer->id)->exists(),
            403, 'A reviewer outside the organization is required.');
    }

    private function suspend(User $reviewer, ContentReport $report): void
    {
        abort_unless($reviewer->can('admin.manage_users'), 403, 'You do not have permission to suspend accounts.');
        $account = User::whereKey($report->subject_user_id)->lockForUpdate()->first();
        abort_unless($account !== null, 409, 'This account no longer exists.');
        ($this->banUserAction)($reviewer, $account);
        DB::table('sessions')->where('user_id', $account->id)->delete();
    }
}
