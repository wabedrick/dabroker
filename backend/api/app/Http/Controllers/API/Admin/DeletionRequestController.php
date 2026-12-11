<?php

namespace App\Http\Controllers\API\Admin;

use App\Http\Controllers\Controller;
use App\Models\ModerationDeletionRequest;
use App\Services\ModerationDeletionService;
use Illuminate\Http\Request;

class DeletionRequestController extends Controller
{
    public function index(Request $request)
    {
        abort_unless($request->user()->hasAnyRole(['admin', 'super_admin']), 403);
        $data = $request->validate(['status' => 'sometimes|in:pending,approved,rejected,all']);

        return response()->json(ModerationDeletionRequest::query()
            ->when(($data['status'] ?? 'pending') !== 'all', fn ($query) => $query->where('status', $data['status'] ?? 'pending'))
            ->with(['requester:id,name', 'reviewer:id,name'])->latest('id')->paginate(20))
            ->header('Cache-Control', 'private, no-store');
    }

    public function store(Request $request, ModerationDeletionService $service)
    {
        $data = $request->validate(['target_type' => 'required|in:user,property,lodging',
            'target_key' => 'required|string|max:64', 'reason' => 'required|string|min:5|max:1000']);

        return response()->json(['data' => $service->request($request->user(), $data['target_type'], $data['target_key'], trim($data['reason']))], 202);
    }

    public function decide(Request $request, string $id, ModerationDeletionService $service)
    {
        $data = $request->validate(['status' => 'required|in:approved,rejected',
            'reason' => 'required_if:status,rejected|nullable|string|min:5|max:1000']);

        return response()->json(['data' => $service->decide($request->user(), $id, $data['status'], $data['reason'] ?? null)]);
    }
}
