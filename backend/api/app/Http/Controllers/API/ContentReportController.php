<?php

namespace App\Http\Controllers\API;

use App\Actions\Safety\FindReportSubjectAction;
use App\Actions\Safety\ReportContentAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Safety\ReportContentRequest;
use Illuminate\Http\JsonResponse;

class ContentReportController extends Controller
{
    public function store(ReportContentRequest $request, FindReportSubjectAction $findReportSubjectAction, ReportContentAction $reportContentAction): JsonResponse
    {
        $data = $request->validated();
        $subject = $findReportSubjectAction($request->user(), $data['type'], (string) $data['id']);
        $saved = $reportContentAction($request->user(), $subject, $data['reason'], $data['details'] ?? null);

        return response()->json(['message' => $saved
            ? 'Thank you. Our team will review your report.'
            : 'You already reported this. Our team has your report.'], $saved ? 201 : 200);
    }
}
