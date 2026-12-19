<?php

namespace App\Http\Controllers\API;

use App\Actions\Moderation\ReportPropertyAction;
use App\Actions\Moderation\ReviewPropertyReportAction;
use App\Enums\PropertyStatus;
use App\Http\Controllers\Controller;
use App\Models\Property;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class PropertyReportController extends Controller
{
    public function store(Request $request, Property $property, ReportPropertyAction $report)
    {
        abort_unless($property->status === PropertyStatus::Approved, 404);
        $data = $request->validate([
            'reason' => 'required|in:duplicate,ownership,misleading,other',
            'details' => 'nullable|string|max:1500',
        ]);
        $saved = $report($request->user(), $property, $data);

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

    public function review(Request $request, string $id, ReviewPropertyReportAction $review)
    {
        $data = $request->validate([
            'status' => 'required|in:under_review,resolved,dismissed',
            'resolution' => 'required_if:status,resolved,dismissed|nullable|string|max:1000',
        ]);

        $review($request->user(), $id, $data);

        return response()->noContent();
    }
}
