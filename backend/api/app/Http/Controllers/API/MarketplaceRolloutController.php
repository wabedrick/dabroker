<?php

namespace App\Http\Controllers\API;

use App\Actions\Marketplace\GrantListingAllowanceAction;
use App\Actions\Marketplace\RevokeListingAllowanceAction;
use App\Actions\Marketplace\SetMarketplaceFeatureFlagAction;
use App\Enums\MarketplaceFeature;
use App\Http\Controllers\Controller;
use App\Http\Requests\Marketplace\GrantListingAllowanceRequest;
use App\Http\Requests\Marketplace\SetFeatureFlagRequest;
use App\Models\MarketplaceFeatureFlag;
use App\Models\MarketplaceListingAllowance;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class MarketplaceRolloutController extends Controller
{
    public function flags()
    {
        return response()->json([
            'markets' => DB::table('marketplace_countries')->orderBy('name')->get(['code', 'name']),
            'flags' => MarketplaceFeatureFlag::orderBy('scope')->orderBy('feature')->get(['scope', 'feature', 'enabled']),
            'defaults' => collect(MarketplaceFeature::cases())->mapWithKeys(fn ($feature) => [
                $feature->value => $feature->defaultEnabled(),
            ]),
        ])->header('Cache-Control', 'private, no-store');
    }

    public function setFlag(SetFeatureFlagRequest $request, string $scope, MarketplaceFeature $feature, SetMarketplaceFeatureFlagAction $setFlag)
    {
        $enabled = $request->validated()['enabled'];
        $setFlag($request->user(), $scope, $feature, $enabled === null ? null : (bool) $enabled);

        return response()->noContent();
    }

    public function allowances()
    {
        return response()->json(MarketplaceListingAllowance::latest('id')->paginate(25))
            ->header('Cache-Control', 'private, no-store');
    }

    public function grant(GrantListingAllowanceRequest $request, GrantListingAllowanceAction $grant)
    {
        $data = $request->validated();

        return response()->json(['data' => $grant($request->user(), $data)], 201);
    }

    public function revoke(Request $request, string $id, RevokeListingAllowanceAction $revoke)
    {
        $revoke($request->user(), MarketplaceListingAllowance::where('public_id', $id)->firstOrFail());

        return response()->noContent();
    }
}
