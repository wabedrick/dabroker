<?php

namespace App\Http\Controllers\API;

use App\Actions\Marketplace\SaveMarketplaceCountryAction;
use App\Actions\Marketplace\SaveMarketplaceOfferAction;
use App\Http\Controllers\Controller;
use App\Http\Requests\Marketplace\SaveCountryRequest;
use App\Http\Requests\Marketplace\SaveOfferRequest;
use App\Models\MarketplaceOffer;
use App\Services\MarketplaceRollout;
use Illuminate\Support\Facades\DB;

class MarketplaceCatalogController extends Controller
{
    public function countries()
    {
        return response()->json(['data' => DB::table('marketplace_countries')
            ->where('active', true)->orderBy('name')->get(['code', 'name'])]);
    }

    public function show(string $country, MarketplaceRollout $rollout)
    {
        $market = DB::table('marketplace_countries')->where('code', strtoupper($country))->where('active', true)
            ->first(['code', 'name', 'currency', 'currency_symbol', 'currency_decimals']);
        abort_unless($market, 404);

        // Nothing is offered that nobody can buy.
        $offers = ! config('marketplace.digital_purchases_enabled') ? [] : MarketplaceOffer::query()->where('country_code', $market->code)->where('active', true)
            ->whereIn('kind', ['owner_plan', 'property_promotion', 'professional_plan'])->orderBy('price_minor')->get();

        return response()->json(['data' => ['country' => $market, 'offers' => $offers, 'configured_features' => $rollout->forCountry($market->code), 'checkout_available' => false,
            'sandbox_checkout_available' => app()->environment('local', 'testing') && (bool) config('marketplace.sandbox_billing')]]);
    }

    public function adminIndex()
    {
        return response()->json([
            'countries' => DB::table('marketplace_countries')->select([
                'code', 'name', 'currency', 'currency_symbol', 'currency_decimals', 'active',
            ])->orderBy('name')->get(),
            'offers' => MarketplaceOffer::orderBy('country_code')->orderBy('kind')->orderBy('price_minor')->get(),
            'evidence_requirements' => \App\Models\MarketplaceEvidenceRequirement::orderBy('country_code')->orderBy('kind')->orderBy('listing_type')->get(),
        ])->header('Cache-Control', 'private, no-store');
    }

    public function updateOffer(SaveOfferRequest $request, string $country, string $code, SaveMarketplaceOfferAction $save)
    {
        $data = $request->validated();

        return response()->json(['data' => $save($request->user(), $country, $code, $data)]);
    }

    public function updateCountry(SaveCountryRequest $request, string $country, SaveMarketplaceCountryAction $save)
    {
        $data = $request->validated();
        $save($country, $data);

        return response()->noContent();
    }
}
