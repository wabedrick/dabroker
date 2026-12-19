<?php

namespace App\Http\Controllers\API;

use App\Notifications\AccountNotification;
use App\Enums\PropertyStatus;
use App\Http\Controllers\Controller;
use App\Http\Requests\Property\StorePropertyRequest;
use App\Http\Requests\Property\UpdatePropertyRequest;
use App\Http\Resources\PropertyResource;
use App\Models\Property;
use App\Models\PropertyOrganization;
use App\Services\MarketplaceVerificationService;
use App\Services\OwnerListingLimit;
use App\Services\PropertyPublication;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\AnonymousResourceCollection;
use Illuminate\Support\Facades\DB;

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

    public function store(StorePropertyRequest $request, MarketplaceVerificationService $verification, PropertyPublication $publication): JsonResponse
    {
        $this->authorize('create', Property::class);
        abort_if($request->user()->hasLegacyListingRole(), 403, 'Complete the legacy account review before adding a listing.');

        $data = $request->validated();
        $creationKey = $data['client_request_id'] ?? null;
        unset($data['client_request_id']);
        $organizationId = $request->validate(['organization' => 'nullable|uuid'])['organization'] ?? null;
        if ($organizationId) {
            $organization = PropertyOrganization::where('public_id', $organizationId)->firstOrFail();
            abort_unless($verification->organizationCanList($organization, $request->user()), 403);
            $data['property_organization_id'] = $organization->id;
        }

        $property = app(\App\Services\ListingCreation::class)->once($request->user(), Property::class, 'owner_id', $creationKey,
            fn (?string $key) => DB::transaction(function () use ($request, $data, $publication, $key): Property {
                $property = $request->user()->properties()->create([
                    'public_id' => $key,
                    ...$data, 'status' => PropertyStatus::Pending, 'approved_by' => null,
                    'approved_at' => null, 'rejection_reason' => null,
                ]);
                $publication->approvePending($property);
                $property = $property->fresh('owner');
                // Runs only for a newly created listing, never for a retried request.
                if ($property->status === PropertyStatus::Pending) {
                    AccountNotification::staff(new AccountNotification(
                        'listing.submitted', 'Property awaiting approval',
                        "{$property->owner?->name} listed \"{$property->title}\" for review.",
                        AccountNotification::target('property_review', $property->public_id),
                    ), exceptUserId: $property->owner_id);
                }

                return $property;
            }, 3), $data['property_organization_id'] ?? null);
        $property->setAttribute('identity_checks', $verification->publicIdentityChecks($property));

        return (new PropertyResource($property))->response()->setStatusCode(201);
    }

    public function update(UpdatePropertyRequest $request, Property $property, OwnerListingLimit $listingLimit, MarketplaceVerificationService $verification): PropertyResource
    {
        $data = $request->validated();
        $ability = array_keys($data) === ['is_available'] ? 'updateAvailability' : 'update';

        $property = DB::transaction(function () use ($data, $ability, $property, $listingLimit, $verification): Property {
            $current = Property::whereKey($property->id)->lockForUpdate()->firstOrFail();
            $this->authorize($ability, $current);
            $wasActive = $current->status === PropertyStatus::Approved && $current->is_available;
            $current->fill($data);
            if ($current->status === PropertyStatus::Approved && $current->isDirty(['country', 'city', 'address', 'latitude', 'longitude'])
                && $verification->requiresVerification($current) && ! $verification->propertyOwnerApproval($current->owner)) {
                $current->forceFill([
                    'status' => PropertyStatus::Pending,
                    'verified_at' => null,
                    'approved_at' => null,
                    'approved_by' => null,
                ]);
                // A published listing that moved needs a fresh review, so staff hear about it.
                AccountNotification::staff(new AccountNotification(
                    'listing.resubmitted', 'Property needs re-approval',
                    "The location of \"{$current->title}\" changed. It is hidden until it is approved again.",
                    AccountNotification::target('property_review', $current->public_id),
                ), exceptUserId: (int) auth()->id());
            }
            if ($current->status === PropertyStatus::Approved) {
                $listingLimit->assertCanPublish($current, $wasActive && ! $current->isDirty('country'));
                if (! $wasActive && $current->is_available) {
                    $verification->assertCanPublish($current);
                }
            }
            $current->save();

            return $current;
        }, 3);

        $property = $property->fresh('owner');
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
