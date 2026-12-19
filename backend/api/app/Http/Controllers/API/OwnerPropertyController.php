<?php

namespace App\Http\Controllers\API;

use App\Actions\Property\CreatePropertyAction;
use App\Actions\Property\UpdatePropertyAction;
use App\Enums\PropertyStatus;
use App\Http\Controllers\Controller;
use App\Http\Requests\Property\StorePropertyRequest;
use App\Http\Requests\Property\UpdatePropertyRequest;
use App\Http\Resources\PropertyResource;
use App\Models\Property;
use App\Services\MarketplaceVerificationService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;

class OwnerPropertyController extends Controller
{
    public function index(Request $request, MarketplaceVerificationService $verification): AnonymousResourceCollection
    {
        $query = $request->user()
            ->properties()->with(['owner.roles', 'owner.latestOwnerIdentity', 'ownershipReview', 'propertyOrganization', 'media'])
            ->where(fn ($query) => $query->whereNull('property_organization_id')
                ->orWhereHas('propertyOrganization', fn ($organization) => $organization->authorizedFor($request->user()->id)))
            ->latest();

        if ($request->filled('status')) {
            $status = PropertyStatus::tryFrom((string) $request->query('status'));

            if ($status) {
                $query->where('status', $status->value);
            }
        }

        $properties = $query->paginate();
        foreach ($properties as $property) {
            $property->setAttribute('identity_checks', $verification->publicIdentityChecks($property));
        }

        return PropertyResource::collection($properties);
    }

    public function store(StorePropertyRequest $request, CreatePropertyAction $createPropertyAction, MarketplaceVerificationService $verification): JsonResponse
    {
        $this->authorize('create', Property::class);
        abort_if($request->user()->hasLegacyListingRole(), 403, 'Complete the legacy account review before adding a listing.');

        $data = $request->validated();
        $creationKey = $data['client_request_id'] ?? null;
        unset($data['client_request_id']);
        $organizationId = $request->validate(['organization' => 'nullable|uuid'])['organization'] ?? null;
        $property = $createPropertyAction($request->user(), $data, $organizationId, $creationKey);
        $property->setAttribute('identity_checks', $verification->publicIdentityChecks($property));

        return (new PropertyResource($property))->response()->setStatusCode(201);
    }

    public function update(UpdatePropertyRequest $request, Property $property, UpdatePropertyAction $updatePropertyAction, MarketplaceVerificationService $verification): PropertyResource
    {
        $property = $updatePropertyAction($request->user(), $property, $request->validated())->fresh('owner');
        $property->setAttribute('identity_checks', $verification->publicIdentityChecks($property));

        return new PropertyResource($property);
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
