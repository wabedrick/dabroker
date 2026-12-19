<?php

namespace App\Http\Controllers\API;

use App\Notifications\AccountNotification;
use App\Http\Controllers\Controller;
use App\Http\Resources\LodgingResource;
use App\Models\Lodging;
use App\Models\PropertyOrganization;
use App\Services\MarketplaceVerificationService;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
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

    public function store(Request $request, MarketplaceVerificationService $verification)
    {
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
        if ($organizationId) {
            $organization = PropertyOrganization::where('public_id', $organizationId)->firstOrFail();
            abort_unless($verification->organizationCanList($organization, $request->user()), 403);
            $validated['property_organization_id'] = $organization->id;
        }
        $validated['host_id'] = Auth::id();
        $validated['status'] = 'pending';

        $creationKey = $validated['client_request_id'] ?? null;
        unset($validated['client_request_id']);
        $lodging = app(\App\Services\ListingCreation::class)->once($request->user(), Lodging::class, 'host_id', $creationKey,
            function (?string $key) use ($validated, $request): Lodging {
                $lodging = Lodging::create([...$validated, 'public_id' => $key]);
                // Runs only for a newly created listing, never for a retried request.
                AccountNotification::staff(new AccountNotification(
                    'listing.submitted', 'Lodging awaiting approval',
                    "{$request->user()->name} listed \"{$lodging->title}\" for review.",
                    AccountNotification::target('lodging_review', $lodging->public_id),
                ), exceptUserId: $request->user()->id);

                return $lodging;
            }, $validated['property_organization_id'] ?? null);

        return (new LodgingResource($lodging))->response()->setStatusCode(201);
    }

    public function update(Request $request, Lodging $lodging, MarketplaceVerificationService $verification)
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

        DB::transaction(function () use ($lodging, $validated, $verification): void {
            $current = Lodging::query()->lockForUpdate()->findOrFail($lodging->id);
            $current->fill($validated);
            if ($current->status === 'approved' && $current->isDirty(['country', 'city', 'address', 'latitude', 'longitude'])
                && $verification->requiresVerification($current)) {
                $current->forceFill(['status' => 'pending', 'approved_at' => null, 'approved_by' => null]);
                // A published listing that moved needs a fresh review, so staff hear about it.
                AccountNotification::staff(new AccountNotification(
                    'listing.resubmitted', 'Lodging needs re-approval',
                    Auth::user()->name." changed the location of \"{$current->title}\". It is hidden until it is approved again.",
                    AccountNotification::target('lodging_review', $current->public_id),
                ), exceptUserId: (int) Auth::id());
            }
            if ($current->status === 'approved' && $current->is_available && $current->isDirty('is_available')) {
                $verification->assertCanPublish($current);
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
