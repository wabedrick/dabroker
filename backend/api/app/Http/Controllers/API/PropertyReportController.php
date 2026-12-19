<?php

namespace App\Http\Controllers\API;

use App\Actions\Moderation\ReportPropertyAction;
use App\Actions\Moderation\ReviewPropertyReportAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Property\ReportPropertyRequest;
use App\Http\Requests\Property\ReviewPropertyReportRequest;
use App\Models\Property;
use Illuminate\Support\Facades\DB;

class PropertyReportController extends Controller
{
    public function store(ReportPropertyRequest $request, Property $property, ReportPropertyAction $report)
    {
        $data = $request->validated();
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

    public function review(ReviewPropertyReportRequest $request, string $id, ReviewPropertyReportAction $review)
    {
        $data = $request->validated();

        $review($request->user(), $id, $data);

        return response()->noContent();
    }
}
