<?php

namespace App\Http\Controllers\API;

use App\Notifications\AccountNotification;
use App\Enums\PropertyStatus;
use App\Http\Controllers\Controller;
use App\Models\ModerationLog;
use App\Models\Property;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class PropertyReportController extends Controller
{
    public function store(Request $request, Property $property)
    {
        abort_unless($property->status === PropertyStatus::Approved, 404);
        $data = $request->validate([
            'reason' => 'required|in:duplicate,ownership,misleading,other',
            'details' => 'nullable|string|max:1500',
        ]);
        $saved = DB::table('property_reports')->insertOrIgnore([
            ...$data, 'reported_by' => $request->user()->id, 'property_id' => $property->id,
            'public_id' => (string) Str::uuid(), 'created_at' => now(), 'updated_at' => now(),
        ]);

        if ($saved) {
            AccountNotification::staff(new AccountNotification(
                'moderation.report', 'Listing reported',
                "\"{$property->title}\" was reported ({$data['reason']}).",
                AccountNotification::target('property', $property->public_id),
            ), exceptUserId: $request->user()->id);
        }

        return response()->json(['message' => $saved ? 'Report submitted for review.' : 'A report already exists.'], $saved ? 201 : 200);
    }

    public function index()
    {
        return DB::table('property_reports as reports')->join('properties', 'properties.id', '=', 'reports.property_id')
            ->latest('reports.id')->paginate(20, [
                'reports.public_id', 'reports.reason', 'reports.details', 'reports.status',
                'reports.resolution', 'reports.created_at', 'properties.title', 'properties.public_id as property_public_id',
            ]);
    }

    public function review(Request $request, string $id)
    {
        $data = $request->validate([
            'status' => 'required|in:under_review,resolved,dismissed',
            'resolution' => 'required_if:status,resolved,dismissed|nullable|string|max:1000',
        ]);

        DB::transaction(function () use ($request, $id, $data): void {
            $query = DB::table('property_reports')->where('public_id', $id);
            $report = $query->lockForUpdate()->first();
            abort_unless($report, 404);
            $property = Property::withTrashed()->findOrFail($report->property_id);
            $reviewer = $request->user();
            abort_if((int) $report->reported_by === (int) $reviewer->id || (int) $property->owner_id === (int) $reviewer->id,
                403, 'An independent reviewer is required.');
            if ($property->property_organization_id) {
                $affiliated = \App\Models\PropertyOrganization::whereKey($property->property_organization_id)
                    ->where(fn ($organization) => $organization->where('representative_id', $reviewer->id)
                        ->orWhereHas('members', fn ($members) => $members->where('user_id', $reviewer->id)->whereNull('revoked_at')))->exists();
                abort_if($affiliated, 403, 'A reviewer outside the organization is required.');
            }
            abort_if(in_array($report->status, ['resolved', 'dismissed'], true), 409);
            $query->update([...$data, 'reviewed_by' => $request->user()->id, 'updated_at' => now()]);
            ModerationLog::create([
                'moderatable_type' => Property::class, 'moderatable_id' => $report->property_id,
                'performed_by' => $request->user()->id, 'action' => 'property_report_reviewed',
                'previous_status' => $report->status, 'new_status' => $data['status'],
                'reason' => $data['resolution'] ?? null,
                'meta' => ['report_id' => $report->public_id],
            ]);
        });

        return response()->noContent();
    }
}
