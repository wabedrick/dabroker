<?php

namespace App\Http\Controllers\API;

use App\Actions\Property\ApprovePropertyAction;
use App\Actions\Property\RejectPropertyAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Property\RejectPropertyRequest;
use App\Http\Resources\PropertyResource;
use App\Models\Property;
use Illuminate\Http\Request;

class PropertyApprovalController extends Controller
{
    public function approve(Request $request, Property $property, ApprovePropertyAction $approvePropertyAction): PropertyResource
    {
        $this->authorize('approve', Property::class);
        $property = $approvePropertyAction($request->user(), $property);

        return new PropertyResource($property->fresh(['owner', 'approver']));
    }

    public function reject(RejectPropertyRequest $request, Property $property, RejectPropertyAction $rejectPropertyAction): PropertyResource
    {
        $this->authorize('approve', Property::class);
        $property = $rejectPropertyAction($request->user(), $property, $request->validated()['reason']);

        return new PropertyResource($property->fresh(['owner', 'approver']));
    }
}
