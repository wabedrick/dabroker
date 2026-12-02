<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Http\Resources\LodgingResource;
use App\Models\Lodging;
use App\Models\PropertyOrganization;
use App\Services\MarketplaceVerificationService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;

class HostLodgingController extends Controller
{
    public function index()
    {
        /** @var \App\Models\User $user */
        $user = Auth::user();

        $lodgings = $user
            ->lodgings()
            ->with(['media', 'rooms', 'host.roles', 'host.permissions'])
            ->latest()
            ->paginate(20);

        return LodgingResource::collection($lodgings);
    }

    public function store(Request $request, MarketplaceVerificationService $verification)
    {
        $validated = $request->validate([
            'title' => 'required|string|max:255',
            'type' => 'required|string|in:hotel,guest_house,lodge,resort,hostel,villa,cabin',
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
        if ($organizationId) {
            $organization = PropertyOrganization::where('public_id', $organizationId)->firstOrFail();
            abort_unless($verification->organizationCanList($organization, $request->user()), 403);
            $validated['property_organization_id'] = $organization->id;
        }
        $validated['host_id'] = Auth::id();
        $validated['status'] = 'pending';

        $lodging = Lodging::create($validated);

        return new LodgingResource($lodging);
    }

    public function update(Request $request, Lodging $lodging)
    {
        if ($lodging->host_id !== Auth::id()) {
            abort(403, 'Unauthorized');
        }

        $validated = $request->validate([
            'title' => 'sometimes|string|max:255',
            'type' => 'sometimes|string|in:hotel,guest_house,lodge,resort,hostel,villa,cabin',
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

        DB::transaction(function () use ($lodging, $validated): void {
            $current = Lodging::query()->lockForUpdate()->findOrFail($lodging->id);
            $current->fill($validated);
            if (config('marketplace.enforce_verification') && $current->status === 'approved'
                && $current->isDirty(['country', 'city', 'address', 'latitude', 'longitude'])) {
                $current->forceFill(['status' => 'pending', 'approved_at' => null, 'approved_by' => null]);
            }
            $current->save();
        }, 3);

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
