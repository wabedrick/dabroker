<?php

namespace App\Http\Controllers\API\Admin;

use App\Actions\Safety\ReviewContentReportAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Safety\ReviewContentReportRequest;
use App\Models\ContentReport;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Validation\Rule;

/** The queue staff work through: everything people reported, oldest open report first. */
class ModerationReportController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        $data = $request->validate([
            'view' => ['nullable', 'in:open,closed'],
            'type' => ['nullable', Rule::in(ContentReport::SUBJECTS)],
            'report' => ['nullable', 'uuid'],
        ]);
        $closed = ($data['view'] ?? 'open') === 'closed';
        $reports = ContentReport::query()
            ->when(isset($data['report']), fn ($query) => $query->where('public_id', $data['report']),
                fn ($query) => $query->whereIn('status', $closed ? ContentReport::CLOSED : ['pending', 'under_review']))
            ->when($data['type'] ?? null, fn ($query, $type) => $query->where('subject_type', $type))
            ->with(['reporter:id,name', 'subjectUser:id,name,status,deleted_at', 'reviewer:id,name'])
            ->orderBy('id', $closed ? 'desc' : 'asc')->paginate(20);
        $complaints = ContentReport::query()->whereIn('subject_user_id', $reports->getCollection()->pluck('subject_user_id')->filter())
            ->groupBy('subject_user_id')->selectRaw('subject_user_id, count(*) as total')->pluck('total', 'subject_user_id');

        return response()->json($reports->through(fn (ContentReport $report): array => $this->present($report, (int) ($complaints[$report->subject_user_id] ?? 0))));
    }

    public function review(ReviewContentReportRequest $request, string $id, ReviewContentReportAction $reviewContentReportAction): JsonResponse
    {
        $data = $request->validated();
        $report = $reviewContentReportAction($request->user(), $id, $data['status'], $data['resolution'] ?? null, $data['action'] ?? 'none');

        return response()->json(['data' => $this->present($report)]);
    }

    /** @return array<string, mixed> */
    private function present(ContentReport $report, int $complaints = 0): array
    {
        $author = $report->subjectUser;

        return [
            ...$report->only(['public_id', 'subject_type', 'reason', 'details', 'status', 'action_taken', 'resolution']),
            'content' => $report->snapshot ?? ['title' => null, 'text' => null, 'public_id' => null, 'image_url' => null],
            'reporter' => $report->reporter?->name,
            'author' => $author ? ['id' => $author->id, 'name' => $author->name,
                'status' => $author->trashed() ? 'deleted' : $author->status, 'reports' => $complaints] : null,
            'reviewer' => $report->reviewer?->name,
            'created_at' => $report->created_at?->toIso8601String(),
            'reviewed_at' => $report->reviewed_at?->toIso8601String(),
        ];
    }
}
