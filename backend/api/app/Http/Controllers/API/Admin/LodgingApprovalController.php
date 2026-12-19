<?php

namespace App\Http\Controllers\API\Admin;

use App\Actions\Lodging\ApproveLodgingAction;
use App\Actions\Lodging\RejectLodgingAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Lodging\RejectLodgingRequest;
use App\Http\Resources\LodgingResource;
use App\Models\Lodging;
use Illuminate\Http\Request;

class LodgingApprovalController extends Controller
{
    public function approve(Request $request, Lodging $lodging, ApproveLodgingAction $approveLodgingAction)
    {
        $lodging = $approveLodgingAction($request->user(), $lodging);

        return new LodgingResource($lodging->fresh(['host', 'approver']));
    }

    public function reject(RejectLodgingRequest $request, Lodging $lodging, RejectLodgingAction $rejectLodgingAction)
    {
        $validated = $request->validated();
        $lodging = $rejectLodgingAction($request->user(), $lodging, $validated['reason']);

        return new LodgingResource($lodging->fresh(['host', 'approver']));
    }
}
