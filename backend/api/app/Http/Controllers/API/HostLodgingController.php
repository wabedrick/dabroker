<?php

namespace App\Http\Controllers\API;

use App\Actions\Lodging\CreateLodgingAction;
use App\Actions\Lodging\UpdateLodgingAction;
use App\Http\Controllers\Controller;
use App\Http\Resources\LodgingResource;
use App\Models\Lodging;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Validation\Rule;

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

    public function store(Request $request, CreateLodgingAction $createLodgingAction)
    {
        // Checked before validation, so a legacy account gets the review message.
        abort_if($request->user()->hasLegacyListingRole(), 403, 'Complete the legacy account review before adding a lodging.');
        $validated = $request->validate([
            'client_request_id' => ['nullable', 'uuid'],
            'title' => 'required|string|max:255',
            'type' => ['required', 'string', Rule::in(Lodging::TYPES)],
            'price_per_night' => 'required|numeric|min:0',
            'currency' => 'required|string|size:3',
            'max_guests' => 'required|integer|min:1',
            'total_rooms' => 'required|integer|min:1',
            'description' => 'required|string',
            'address' => 'nullable|string',
            'city' => 'required|string',
            'state' => 'nullable|string',
            'country' => 'required|string',
            'postal_code' => 'nullable|string',
            'latitude' => 'nullable|numeric',
            'longitude' => 'nullable|numeric',
            'amenities' => 'nullable|array',
            'rules' => 'nullable|array',
        ]);

        $organizationId = $request->validate(['organization' => 'nullable|uuid'])['organization'] ?? null;
        $creationKey = $validated['client_request_id'] ?? null;
        unset($validated['client_request_id']);
        $lodging = $createLodgingAction($request->user(), $validated, $organizationId, $creationKey);

        return (new LodgingResource($lodging))->response()->setStatusCode(201);
    }

    public function update(Request $request, Lodging $lodging, UpdateLodgingAction $updateLodgingAction)
    {
        if ($lodging->host_id !== Auth::id()) {
            abort(403, 'Unauthorized');
        }

        $validated = $request->validate([
            'title' => 'sometimes|string|max:255',
            'type' => ['sometimes', 'string', Rule::in(Lodging::TYPES)],
            'price_per_night' => 'sometimes|numeric|min:0',
            'currency' => 'sometimes|string|size:3',
            'max_guests' => 'sometimes|integer|min:1',
            'total_rooms' => 'sometimes|integer|min:1',
            'description' => 'sometimes|string',
            'address' => 'nullable|string',
            'city' => 'sometimes|string',
            'state' => 'nullable|string',
            'country' => 'sometimes|string',
            'postal_code' => 'nullable|string',
            'latitude' => 'nullable|numeric',
            'longitude' => 'nullable|numeric',
            'amenities' => 'nullable|array',
            'rules' => 'nullable|array',
            'is_available' => 'sometimes|boolean',
        ]);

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
