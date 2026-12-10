<?php

namespace App\Http\Controllers\API;

use App\Http\Controllers\Controller;
use App\Models\Property;
use App\Services\MarketplaceEntitlements;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class OwnerStatisticsController extends Controller
{
    public function __invoke(Request $request, MarketplaceEntitlements $entitlements)
    {
        $data = $request->validate(['country' => 'required|string|size:2', 'days' => 'sometimes|integer|min:1|max:365', 'organization' => 'nullable|uuid']);
        $country = strtoupper($data['country']);
        $market = DB::table('marketplace_countries')->where('code', $country)->where('active', true)->first();
        abort_unless($market, 404);
        $organization = isset($data['organization']) ? \App\Models\PropertyOrganization::where('public_id', $data['organization'])->firstOrFail() : null;
        abort_if($organization && (int) $organization->representative_id !== (int) $request->user()->id, 403);
        abort_unless(in_array('advanced_statistics', $entitlements->features($country, $organization?->id, $request->user()->id), true), 403, 'This account does not have advanced statistics for this country.');
        $days = (int) ($data['days'] ?? 30);
        $since = now()->subDays($days);
        $properties = Property::query()->when($organization,
            fn ($q) => $q->where('property_organization_id', $organization->id),
            fn ($q) => $q->where('owner_id', $request->user()->id)->whereNull('property_organization_id'))
            ->where(fn ($q) => $q->where('country', $country)->orWhere('country', $market->name))
            ->select(['id', 'public_id', 'title', 'status', 'is_available'])
            ->withCount(['inquiries as enquiries' => fn ($q) => $q->where('created_at', '>=', $since),
                'favoritedBy as saves' => fn ($q) => $q->where('property_favorites.created_at', '>=', $since)])
            ->orderByDesc('enquiries')->orderBy('id')->paginate(20);

        return response()->json(['data' => $properties->through(fn ($property) => [
            'id' => $property->public_id, 'title' => $property->title,
            'status' => $property->status, 'is_available' => $property->is_available,
            'enquiries' => $property->enquiries, 'saves' => $property->saves,
        ])->items(), 'current_page' => $properties->currentPage(), 'last_page' => $properties->lastPage(),
            'days' => $days, 'since' => $since->toIso8601String()])->header('Cache-Control', 'private, no-store');
    }
}
