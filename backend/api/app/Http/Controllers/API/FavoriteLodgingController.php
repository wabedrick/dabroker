<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Http\Resources\LodgingResource;
use App\Models\Lodging;
use Illuminate\Http\Request;

class FavoriteLodgingController extends Controller
{
    public function index(Request $request)
    {
        $items = Lodging::approved()->where('is_available', true)->whereNotIn('type', Lodging::PROPERTY_ONLY_TYPES)
            ->whereHas('favoritedBy', fn ($q) => $q->where('users.id', $request->user()->id))
            ->with(['host.roles', 'host.media', 'media', 'ownershipReview', 'propertyOrganization'])
            ->withAvg('ratings as average_rating', 'rating')->withCount('ratings')
            ->withExists(['favoritedBy as is_favorited' => fn ($q) => $q->where('users.id', $request->user()->id)])
            ->latest()->paginate(20);

        return LodgingResource::collection($items)->response()->header('Cache-Control', 'private, no-store');
    }

    public function store(Request $request, Lodging $lodging)
    {
        abort_unless($lodging->status === 'approved' && $lodging->is_available
            && ! in_array($lodging->type, Lodging::PROPERTY_ONLY_TYPES, true), 422, 'Only available, approved lodgings can be saved.');
        // The unique pair makes repeated taps and retries harmless.
        \Illuminate\Support\Facades\DB::table('lodging_favorites')->insertOrIgnore([
            'user_id' => $request->user()->id, 'lodging_id' => $lodging->id, 'created_at' => now(), 'updated_at' => now(),
        ]);

        return response()->json(['message' => 'Lodging saved.'], 201);
    }

    public function destroy(Request $request, Lodging $lodging)
    {
        $lodging->favoritedBy()->detach($request->user()->id);

        return response()->json(['message' => 'Lodging removed from saved listings.']);
    }
}
