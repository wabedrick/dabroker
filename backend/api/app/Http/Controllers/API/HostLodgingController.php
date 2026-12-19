<?php

namespace App\Http\Controllers\API;

use App\Actions\Lodging\CreateLodgingAction;
use App\Actions\Lodging\UpdateLodgingAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Lodging\StoreLodgingRequest;
use App\Http\Requests\Lodging\UpdateLodgingRequest;
use App\Http\Resources\LodgingResource;
use App\Models\Lodging;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;

class HostLodgingController extends Controller
{
    public function show(Lodging $lodging)
    {
        abort_unless($lodging->host_id === Auth::id(), 403);

        return new LodgingResource($lodging->load(['media', 'rooms.media', 'propertyOrganization', 'ownershipReview']));
    }

    public function index()
    {
        /** @var \App\Models\User $user */
        $user = Auth::user();

        $lodgings = $user
            ->lodgings()
            ->where(fn ($query) => $query->whereNull('property_organization_id')
                ->orWhereHas('propertyOrganization', fn ($organization) => $organization->authorizedFor($user->id)))
            ->with(['media', 'rooms', 'host.roles', 'host.permissions', 'host.media', 'ownershipReview', 'propertyOrganization'])
            ->withAvg('ratings as average_rating', 'rating')
            ->withCount('ratings')
            ->latest()
            ->paginate(20);

        return LodgingResource::collection($lodgings);
    }

    public function store(StoreLodgingRequest $request, CreateLodgingAction $createLodgingAction)
    {
        $lodging = $createLodgingAction($request->user(), $request->lodgingFields(),
            $request->validated('organization'), $request->validated('client_request_id'));

        return (new LodgingResource($lodging))->response()->setStatusCode(201);
    }

    public function update(UpdateLodgingRequest $request, Lodging $lodging, UpdateLodgingAction $updateLodgingAction)
    {
        $validated = $request->validated();

        $updateLodgingAction($request->user(), $lodging, $validated);

        return new LodgingResource($lodging->fresh());
    }

    public function destroy(Lodging $lodging)
    {
        if ($lodging->host_id !== Auth::id()) {
            abort(403, 'Unauthorized');
        }

        $lodging->delete();

        return response()->json(['message' => 'Lodging deleted successfully']);
    }
}
