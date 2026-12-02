<?php

namespace App\Http\Controllers\API;

use App\Enums\PropertyStatus;
use App\Http\Controllers\Controller;
use App\Http\Requests\Property\StorePropertyRequest;
use App\Http\Requests\Property\UpdatePropertyRequest;
use App\Http\Resources\PropertyResource;
use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Services\MarketplaceVerificationService;
use App\Services\OwnerListingLimit;
use Illuminate\Support\Facades\DB;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;

class OwnerPropertyController extends Controller
{
    public function index(Request $request): AnonymousResourceCollection
    {
        $query = $request->user()
            ->properties()
            ->latest();

        if ($request->filled('status')) {
            $status = PropertyStatus::tryFrom((string) $request->query('status'));

            if ($status) {
                $query->where('status', $status->value);
            }
        }

        return PropertyResource::collection($query->paginate());
    }

    public function store(StorePropertyRequest $request, MarketplaceVerificationService $verification): JsonResponse
    {
        $this->authorize('create', Property::class);

        $data = $request->validated();
        $organizationId = $request->validate(['organization' => 'nullable|uuid'])['organization'] ?? null;
        if ($organizationId) {
            $organization = PropertyOrganization::where('public_id', $organizationId)->firstOrFail();
            abort_unless($verification->organizationCanList($organization, $request->user()), 403);
            $data['property_organization_id'] = $organization->id;
        }

        $property = $request->user()->properties()->create([
            ...$data,
            'status' => PropertyStatus::Pending,
            'approved_by' => null,
            'approved_at' => null,
            'rejection_reason' => null,
        ]);

        return (new PropertyResource($property->fresh('owner')))
            ->response()
            ->setStatusCode(201);
    }

    public function update(UpdatePropertyRequest $request, Property $property, OwnerListingLimit $listingLimit): PropertyResource
    {
        $this->authorize('update', $property);

        $property = DB::transaction(function () use ($request, $property, $listingLimit): Property {
            $current = Property::whereKey($property->id)->lockForUpdate()->firstOrFail();
            $this->authorize('update', $current);
            $wasActive = $current->status === PropertyStatus::Approved && $current->is_available;
            $current->fill($request->validated());
            if ($current->status === PropertyStatus::Approved && config('marketplace.enforce_verification')
                && $current->isDirty(['country', 'city', 'address', 'latitude', 'longitude'])) {
                $current->forceFill([
                    'status' => PropertyStatus::Pending,
                    'verified_at' => null,
                    'approved_at' => null,
                    'approved_by' => null,
                ]);
            }
            if ($current->status === PropertyStatus::Approved) {
                $listingLimit->assertCanPublish($current, $wasActive && ! $current->isDirty('country'));
            }
            $current->save();

            return $current;
        }, 3);

        return new PropertyResource($property->fresh('owner'));
    }

    public function destroy(Request $request, Property $property): JsonResponse
    {
        $this->authorize('delete', $property);

        $property->delete();

        return response()->json([
            'message' => 'Property deleted successfully.',
        ]);
    }
}
