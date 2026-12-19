<?php

namespace App\Actions\Moderation;

use App\Models\ModerationLog;
use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Models\User;
use Illuminate\Support\Facades\DB;

/**
 * Moves a report on or closes it. The reviewer must be independent of the
 * reporter, the owner and the owner's organization. Closed reports stay closed.
 */
final class ReviewPropertyReportAction
{
    /** @param  array{status: string, resolution?: ?string}  $data */
    public function __invoke(User $reviewer, string $reportId, array $data): void
    {
        DB::transaction(function () use ($reviewer, $reportId, $data): void {
            $query = DB::table('property_reports')->where('public_id', $reportId);
            $report = $query->lockForUpdate()->first();
            abort_unless($report, 404);
            $property = Property::withTrashed()->findOrFail($report->property_id);
            abort_if((int) $report->reported_by === (int) $reviewer->id || (int) $property->owner_id === (int) $reviewer->id,
                403, 'An independent reviewer is required.');
            if ($property->property_organization_id) {
                $affiliated = PropertyOrganization::whereKey($property->property_organization_id)
                    ->where(fn ($organization) => $organization->where('representative_id', $reviewer->id)
                        ->orWhereHas('members', fn ($members) => $members->where('user_id', $reviewer->id)->whereNull('revoked_at')))->exists();
                abort_if($affiliated, 403, 'A reviewer outside the organization is required.');
            }
            abort_if(in_array($report->status, ['resolved', 'dismissed'], true), 409);
            $query->update([...$data, 'reviewed_by' => $reviewer->id, 'updated_at' => now()]);
            ModerationLog::create([
                'moderatable_type' => Property::class, 'moderatable_id' => $report->property_id,
                'performed_by' => $reviewer->id, 'action' => 'property_report_reviewed',
                'previous_status' => $report->status, 'new_status' => $data['status'],
                'reason' => $data['resolution'] ?? null,
                'meta' => ['report_id' => $report->public_id],
            ]);
        });
    }
}
