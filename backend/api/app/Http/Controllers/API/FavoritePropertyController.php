<?php

namespace App\Http\Controllers\API;

use App\Enums\PropertyStatus;
use App\Http\Controllers\Controller;
use App\Http\Resources\PropertyResource;
use App\Models\Property;
use App\Models\PropertyFavorite;
use App\Services\MarketplaceVerificationService;
use App\Services\UserBlocks;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Str;

class FavoritePropertyController extends Controller
{
    public function index(Request $request, MarketplaceVerificationService $verification): JsonResponse
    {
        $favorites = $request->user()
            ->favoriteProperties()->approved()->where('is_available', true)
            ->with(['owner.roles', 'owner.latestOwnerIdentity', 'media', 'ownershipReview', 'propertyOrganization'])
            ->latest('property_favorites.created_at')
            ->paginate(max(1, min($request->integer('per_page', 15), 100)));

        foreach ($favorites as $property) {
            $property->setAttribute('owner_identity_verified', $property->owner && $verification->propertyOwnerApproval($property->owner) !== null);
        }

        return PropertyResource::collection($favorites)->response()->header('Cache-Control', 'private, no-store');
    }

    public function store(Request $request, Property $property, UserBlocks $userBlocks): JsonResponse
    {
        $this->authorizeFavorite($property);
        // Owners see who saved their listing, so a block must stop this too.
        $userBlocks->assertCanInteract($request->user()->id, $property->owner_id);

        $favorite = PropertyFavorite::firstOrCreate(
            [
                'user_id' => $request->user()->id,
                'property_id' => $property->id,
            ],
            [
                'public_id' => (string) Str::uuid(),
                'owner_id' => $property->owner_id,
            ],
        );

        $favorite->forceFill(['owner_read_at' => null])->save();

        return response()->json([
            'message' => 'Property saved to favorites.',
        ], 201);
    }

    public function destroy(Request $request, Property $property): JsonResponse
    {
        $request->user()
            ->favoriteProperties()
            ->detach($property->id);

        return response()->json([
            'message' => 'Property removed from favorites.',
        ]);
    }

    private function authorizeFavorite(Property $property): void
    {
        abort_if($property->status !== PropertyStatus::Approved, 422, 'Only approved properties can be favorited.');
    }
}
