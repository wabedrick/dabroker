<?php

namespace App\Http\Controllers\API\Admin;

use App\Http\Controllers\Controller;
use App\Http\Requests\Admin\DecideDeletionRequestRequest;
use App\Http\Requests\Admin\ListDeletionRequestsRequest;
use App\Http\Requests\Admin\StoreDeletionRequestRequest;
use App\Models\ModerationDeletionRequest;
use App\Services\ModerationDeletionService;

class DeletionRequestController extends Controller
{
    public function index(ListDeletionRequestsRequest $request)
    {
        $data = $request->validated();

        return response()->json(ModerationDeletionRequest::query()
            ->when(($data['status'] ?? 'pending') !== 'all', fn ($query) => $query->where('status', $data['status'] ?? 'pending'))
            ->with(['requester:id,name', 'reviewer:id,name'])->latest('id')->paginate(20))
            ->header('Cache-Control', 'private, no-store');
    }

    public function store(StoreDeletionRequestRequest $request, ModerationDeletionService $service)
    {
        $data = $request->validated();

        return response()->json(['data' => $service->request($request->user(), $data['target_type'], $data['target_key'], trim($data['reason']))], 202);
    }

    public function decide(DecideDeletionRequestRequest $request, string $id, ModerationDeletionService $service)
    {
        $data = $request->validated();

        return response()->json(['data' => $service->decide($request->user(), $id, $data['status'], $data['reason'] ?? null)]);
    }
}
